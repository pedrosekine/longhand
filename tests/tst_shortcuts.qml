import QtQuick
import QtTest
import "../plugin-page/Shortcuts.js" as Sc

// The keys: how a key event is written, what a hand-written keys.json may
// say, and what moving a key is allowed to do.
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_shortcuts.qml
TestCase {
  name: "Shortcuts"

  function ev(key, mods) { return { key: key, modifiers: mods || 0 } }

  function init() { Sc.load({}) }

  function test_events_are_written_one_way() {
    compare(Sc.fromEvent(ev(Qt.Key_P, Qt.ControlModifier | Qt.ShiftModifier)), "Ctrl+Shift+P")
    compare(Sc.fromEvent(ev(Qt.Key_Return, Qt.ControlModifier)), "Ctrl+Enter")
    compare(Sc.fromEvent(ev(Qt.Key_Enter, Qt.ControlModifier | Qt.KeypadModifier)), "Ctrl+Enter")
    compare(Sc.fromEvent(ev(Qt.Key_Backtab, Qt.ShiftModifier)), "Shift+Tab")
    compare(Sc.fromEvent(ev(Qt.Key_Up, Qt.AltModifier)), "Alt+Up")
    compare(Sc.fromEvent(ev(Qt.Key_QuoteLeft, Qt.ControlModifier)), "Ctrl+`")
    compare(Sc.fromEvent(ev(Qt.Key_T)), "T")
    // A symbol says its own Shift: Ctrl+Shift+= is Ctrl and the plus.
    compare(Sc.fromEvent(ev(Qt.Key_Plus, Qt.ControlModifier | Qt.ShiftModifier)), "Ctrl+Plus")
    compare(Sc.fromEvent(ev(Qt.Key_Question, Qt.ControlModifier | Qt.ShiftModifier)), "Ctrl+?")
    compare(Sc.fromEvent(ev(Qt.Key_Control, Qt.ControlModifier)), "")
    // A dead key is what it prints: US-International's backtick.
    compare(Sc.fromEvent(ev(Qt.Key_Dead_Grave, Qt.ControlModifier)), "Ctrl+`")
    // A German keyboard's ß has no capital of one letter: it stays ß, not SS.
    compare(Sc.fromEvent(ev(Qt.Key_ssharp, Qt.ControlModifier | Qt.AltModifier)), "Ctrl+Alt+ß")
    compare(Sc.canonical("ctrl+ß"), "Ctrl+ß")
    compare(Sc.fromEvent(ev(Qt.Key_Eacute, Qt.ControlModifier)), "Ctrl+É")
    // Cmd+` is macOS's (the app's next window): there code is Cmd+E only.
    compare(Sc.hit(ev(Qt.Key_Dead_Grave, Qt.ControlModifier), "code"), Qt.platform.os !== "osx")
    verify(Sc.hit(ev(Qt.Key_E, Qt.ControlModifier), "code"))
    // The panes, left to right, are the digits (2026-10-27); Ctrl+\ and its
    // Shift, which arrives as the bar, open and close the side ones.
    verify(Sc.hit(ev(Qt.Key_1, Qt.ControlModifier), "pane1"))
    verify(Sc.hit(ev(Qt.Key_2, Qt.ControlModifier), "pane2"))
    verify(Sc.hit(ev(Qt.Key_3, Qt.ControlModifier), "pane3"))
    // The dashboard straight, with Alt (2026-10-30); Ctrl+2 stays the flip.
    verify(Sc.hit(ev(Qt.Key_2, Qt.ControlModifier | Qt.AltModifier), "dashGo"))
    verify(!Sc.hit(ev(Qt.Key_2, Qt.ControlModifier | Qt.AltModifier), "pane2"))
    verify(!Sc.hit(ev(Qt.Key_2, Qt.ControlModifier), "dashGo"))
    verify(Sc.hit(ev(Qt.Key_Backslash, Qt.ControlModifier), "sidebar"))
    verify(Sc.hit(ev(Qt.Key_Bar, Qt.ControlModifier | Qt.ShiftModifier), "day"))
    verify(!Sc.hit(ev(Qt.Key_BracketLeft, Qt.ControlModifier), "sidebar"))
    // Opt+← is a word on a Mac: the panes are Cmd+Opt+← there (macDefaults).
    compare(Sc.hit(ev(Qt.Key_Left, Qt.AltModifier), "paneLeft"), Qt.platform.os !== "osx")
    compare(Sc.hit(ev(Qt.Key_Left, Qt.ControlModifier | Qt.AltModifier), "paneLeft"), Qt.platform.os === "osx")
    // Opt+[ types “ on a Mac: the day before is Cmd+Opt+[ there.
    compare(Sc.hit(ev(Qt.Key_BracketLeft, Qt.AltModifier), "dayPrev"), Qt.platform.os !== "osx")
    compare(Sc.hit(ev(Qt.Key_BracketLeft, Qt.ControlModifier | Qt.AltModifier), "dayPrev"), Qt.platform.os === "osx")
  }

  function test_spellings() {
    compare(Sc.canonical("ctrl+shift+p"), "Ctrl+Shift+P")
    compare(Sc.canonical("Shift+Ctrl+P"), "Ctrl+Shift+P")
    compare(Sc.canonical("Ctrl++"), "Ctrl+Plus")
    compare(Sc.canonical("control+return"), "Ctrl+Enter")
    compare(Sc.canonical("Super+Escape"), "Super+Esc")
    compare(Sc.canonical("Shift+/"), "/")
    compare(Sc.canonical("Hyper+P"), "")
    compare(Sc.canonical("Ctrl+Nonsense"), "")
  }

  function test_show() {
    var onMac = Qt.platform.os === "osx"
    compare(Sc.show("Alt+Up"), onMac ? "Opt+↑" : "Alt+↑")
    compare(Sc.show("T"), "t")
    compare(Sc.show("Ctrl+T"), onMac ? "Cmd+T" : "Ctrl+T")
    compare(Sc.show("Ctrl+Plus"), onMac ? "Cmd++" : "Ctrl++")
    // Super is Windows'/macOS's own key there, said first, as the manual says it.
    compare(Sc.show("Alt+Super+P"), Qt.platform.os === "windows" ? "Win+Alt+P" : onMac ? "Ctrl+Opt+P" : "Alt+Super+P")
    compare(Sc.show("Super"), "Super")
  }

  function test_defaults_hit() {
    verify(Sc.hit(ev(Qt.Key_B, Qt.ControlModifier), "bold"))
    verify(!Sc.hit(ev(Qt.Key_B, Qt.ControlModifier | Qt.ShiftModifier), "bold"))
    verify(!Sc.hit(ev(Qt.Key_B, Qt.ControlModifier | Qt.ShiftModifier), "sidebar"))   // gone 2026-10-27
    verify(Sc.hit(ev(Qt.Key_Equal, Qt.ControlModifier), "zoomIn"))
    verify(Sc.hit(ev(Qt.Key_Plus, Qt.ControlModifier | Qt.ShiftModifier), "zoomIn"))
    verify(Sc.hit(ev(Qt.Key_Z, Qt.ControlModifier | Qt.ShiftModifier), "redo"))
    verify(Sc.hit(ev(Qt.Key_Y, Qt.ControlModifier), "redo"))
  }

  // The keyboard pass (2026-11-25): one rule for the same act in every
  // place it is done.
  function test_the_same_act_has_the_same_keys() {
    // The Menu key is a key, not a modifier alone; Shift+F10 beside it.
    compare(Sc.fromEvent(ev(Qt.Key_Menu)), "Menu")
    verify(Sc.hit(ev(Qt.Key_Menu), "menu"))
    verify(Sc.hit(ev(Qt.Key_F10, Qt.ShiftModifier), "menu"))
    compare(Sc.canonical("menu"), "Menu")
    // Ctrl+S answers.
    verify(Sc.hit(ev(Qt.Key_S, Qt.ControlModifier), "save"))
    // Find: F3 and the arrows, the note's and a PDF's; on a Mac Cmd+G,
    // as every Mac app has it (F3 is Mission Control there).
    if (Qt.platform.os === "osx") {
      verify(Sc.hit(ev(Qt.Key_G, Qt.ControlModifier), "findNext"))
      verify(Sc.hit(ev(Qt.Key_G, Qt.ControlModifier | Qt.ShiftModifier), "findPrev"))
      verify(!Sc.hit(ev(Qt.Key_F3), "findNext"))
    } else {
      verify(Sc.hit(ev(Qt.Key_F3), "findNext"))
      verify(Sc.hit(ev(Qt.Key_F3, Qt.ShiftModifier), "findPrev"))
    }
    verify(Sc.hit(ev(Qt.Key_Down), "findNext"))
    verify(Sc.hit(ev(Qt.Key_Up), "findPrev"))
    // F2 renames and Backspace removes wherever they do one of them.
    var renames = ["dashRename", "settingsRename", "notebookCorrect"]
    for (var i = 0; i < renames.length; i++) verify(Sc.keysOf(renames[i]).indexOf("F2") >= 0, renames[i])
    var drops = ["dashDrop", "settingsForget", "notebookForget", "marginDecline", "pdfRemove"]
    for (var j = 0; j < drops.length; j++) {
      verify(Sc.keysOf(drops[j]).indexOf("Del") >= 0, drops[j] + " Del")
      verify(Sc.keysOf(drops[j]).indexOf("Backspace") >= 0, drops[j] + " Backspace")
    }
    // Space ticks on a row, as on the dashboard; Ctrl+L as in the note.
    verify(Sc.hit(ev(Qt.Key_Space), "listDone"))
    verify(Sc.hit(ev(Qt.Key_L, Qt.ControlModifier), "listDone"))
    // A bare letter in the sidebar finds a project: P and W are Alt's only.
    verify(!Sc.hit(ev(Qt.Key_P), "listPage"))
    // On a Mac Option types a letter: Cmd+Opt there, the page with Shift
    // too (Cmd+Opt+P is the window's pin).
    if (Qt.platform.os === "osx") verify(Sc.hit(ev(Qt.Key_P, Qt.ControlModifier | Qt.AltModifier | Qt.ShiftModifier), "listPage"))
    else verify(Sc.hit(ev(Qt.Key_P, Qt.AltModifier), "listPage"))
    verify(!Sc.hit(ev(Qt.Key_W), "listWeek"))
    // `?` in every list that is not typed in.
    var lists = ["dash", "lists", "files", "calendar", "pdf", "paper", "export", "margin", "settings", "notebook", "autonomy", "folders", "checkin"]
    for (var k = 0; k < lists.length; k++) verify(Sc.byId.keysHere.places.indexOf(lists[k]) >= 0, "? in " + lists[k])
    // Every place an action names is a place the sheet can say.
    for (var a = 0; a < Sc.actions.length; a++)
      for (var p = 0; p < Sc.actions[a].places.length; p++)
        verify(Sc.places[Sc.actions[a].places[p]] !== undefined, Sc.actions[a].id + ": " + Sc.actions[a].places[p])
  }

  // The six keys from outside are said in the system's words.
  function test_the_system_is_named() {
    var rows = Sc.rows("", { owned: true, actions: [{ id: "page", does: "Page", keys: ["Alt+Super+="], own: ["Alt+Super+="] }] })
    var page = rows.filter(function (r) { return r.id === "hypr:page" })[0]
    compare(page.where, Sc.systemName)
    compare(Sc.systemName, Qt.platform.os === "windows" ? "Windows" : Qt.platform.os === "osx" ? "macOS" : "Hyprland")
  }

  // The review of 2026-12-09: a click and a place in the system's words,
  // the sheets' keys movable, and ⌫ wherever Del removes (a MacBook's Del
  // is Fn+⌫).
  function test_said_here_and_reachable() {
    var onMac = Qt.platform.os === "osx"
    compare(Sc.ctrlClick(), onMac ? "Cmd+click" : "Ctrl+click")
    verify(Sc.byId.openTab.does.indexOf(Sc.ctrlClick()) >= 0, Sc.byId.openTab.does)
    compare(Sc.placeName("switcher"), "in the switcher (" + Sc.label("switcher") + ")")
    Sc.load({ switcher: ["Ctrl+P"] })
    compare(Sc.placeName("switcher"), "in the switcher (" + Sc.show("Ctrl+P") + ")")
    Sc.load({})
    var named = ["pdfReadingNote", "openReply", "checkinSkip", "checkinClear", "autonomyNext", "foldersSwitch", "horizonDefault"]
    for (var i = 0; i < named.length; i++) verify(Sc.keysOf(named[i]).length > 0, named[i] + " has a key")
    verify(Sc.keysOf("checkinSkip").indexOf("Shift+Backspace") >= 0)
    verify(Sc.keysOf("horizonDefault").indexOf("Backspace") >= 0)
    compare(Sc.keysOf("listArchive").indexOf("Ctrl+Backspace") >= 0, onMac)
    verify(Sc.rows("check-in").some(function (r) { return r.id === "checkinSkip" }))
  }

  // A French keyboard's digit row types & é " ' ( - è _ ç à: in a chord
  // it is its digit too, unless the key is an action's own.
  function test_azerty_digits() {
    verify(Sc.hit(ev(Qt.Key_Ampersand, Qt.ControlModifier), "pane1"))
    verify(Sc.hit(ev(Qt.Key_Eacute, Qt.ControlModifier), "pane2"))
    verify(Sc.hit(ev(Qt.Key_QuoteDbl, Qt.ControlModifier), "pane3"))
    var proj = Qt.platform.os === "osx" ? Qt.MetaModifier | Qt.AltModifier : Qt.AltModifier
    verify(Sc.hit(ev(Qt.Key_Ccedilla, proj), "projectKey"))
    compare(Sc.digitOf(ev(Qt.Key_Ccedilla, proj)), 9)
    compare(Sc.digitOf(ev(Qt.Key_7, proj)), 7)
    compare(Sc.digitOf(ev(Qt.Key_A, proj)), -1)
    // Ctrl+- zooms out, as it says; a bare & stays a &.
    verify(Sc.hit(ev(Qt.Key_Minus, Qt.ControlModifier), "zoomOut"))
    verify(!Sc.hit(ev(Qt.Key_Ampersand), "dashCourse"))
  }

  // The digit key under the finger, from its scan code (2026-12-09, the
  // review): Windows's AltGr gave Ctrl+Alt+3 a German ³ or a French #, and
  // a French Alt+- (the 6 key) lost Alt+6 to the agent pane's rating.
  function test_digit_keys_where_they_sit() {
    if (Qt.platform.os === "osx") return   // a Mac gives no scan code
    var win = Qt.platform.os === "windows"
    function at(key, mods, digit, text) {   // the key where `digit` sits
      return { key: key, modifiers: mods, text: text || "", nativeScanCode: digit === "-" ? (win ? 12 : 20) : (win ? 1 : 9) + (digit === 0 ? 10 : digit) }
    }
    var altGr = Qt.ControlModifier | Qt.AltModifier
    // Outside a box: the chord is its digit, whatever the layout typed.
    Sc.useBox(function () { return false })
    verify(Sc.hit(at(0xb3, altGr, 3, "³"), "roomSwap"))   // German
    verify(Sc.hit(at(Qt.Key_NumberSign, altGr, 3, "#"), "roomSwap"))   // French
    verify(Sc.hit(at(Qt.Key_Ampersand, altGr, 1), "sideSpace"))
    verify(Sc.hit(at(Qt.Key_Minus, Qt.AltModifier, 6), "projectKey"))   // French Alt+6
    compare(Sc.digitOf(at(Qt.Key_Minus, Qt.AltModifier, 6)), 6)
    verify(Sc.hit(at(Qt.Key_Minus, Qt.AltModifier, 6), "dayNotHelpful"))   // read first in the pane
    // An English Alt+- is the minus key, no digit; Ctrl+- still zooms out.
    verify(!Sc.hit(at(Qt.Key_Minus, Qt.AltModifier, "-"), "projectKey"))
    compare(Sc.digitOf(at(Qt.Key_Minus, Qt.AltModifier, "-")), -1)
    Sc.load({ pane2: ["Ctrl+6"] })
    verify(!Sc.hit(at(Qt.Key_Minus, Qt.ControlModifier, 6), "pane2"))
    verify(Sc.hit(at(Qt.Key_Minus, Qt.ControlModifier, 6), "zoomOut"))
    Sc.load({})
    // Shift, or no Ctrl, Alt or Super: no digit.
    verify(!Sc.hit(at(Qt.Key_Exclam, Qt.ControlModifier | Qt.ShiftModifier, 1), "pane1"))
    verify(!Sc.hit(at(Qt.Key_Ampersand, 0, 1, "&"), "pane1"))
    // In a box AltGr types: # stays a # on a French keyboard.
    Sc.useBox(function () { return true })
    verify(!Sc.hit(at(Qt.Key_NumberSign, altGr, 3, "#"), "roomSwap"))
    verify(Sc.hit(at(Qt.Key_Ampersand, Qt.ControlModifier, 1), "pane1"))
    Sc.useBox(function () { return true })
  }

  // No two actions that can be pressed in the same place share a key.
  function test_no_default_collides() {
    for (var i = 0; i < Sc.actions.length; i++) {
      var a = Sc.actions[i]
      for (var j = 0; j < a.keys.length; j++) {
        var c = Sc.check(a.id, a.keys[j])
        verify(c.ok, a.id + " " + a.keys[j] + ": " + c.reason)
        compare(c.taken.length, 0, a.id + " " + a.keys[j] + " also " + c.taken.join(","))
      }
    }
  }

  // The keys macOS keeps for itself (2026-11-28): on a Mac the actions on
  // them have the Mac's own, and the sheet will not put one back there.
  function test_mac_keys() {
    var onMac = Qt.platform.os === "osx"
    for (var id in Sc.macDefaults) {
      verify(Sc.byId[id] !== undefined, "macDefaults: " + id + " is an action")
      var ks = Sc.macDefaults[id]
      verify(ks.length > 0, id + " has a key on macOS")
      for (var i = 0; i < ks.length; i++) {
        verify(ks[i] !== "", id + ": a key that parses")
        verify(Sc.macOwnKeys[ks[i]] === undefined, id + " " + ks[i] + " is not macOS's own")
      }
      if (onMac) compare(Sc.defaults(id).join(), ks.join(), id + " takes the Mac's keys")
    }
    // Every default on the Mac is free of macOS's own keys.
    if (onMac)
      for (var a = 0; a < Sc.actions.length; a++)
        for (var j = 0; j < Sc.actions[a].keys.length; j++)
          verify(Sc.macOwnKeys[Sc.actions[a].keys[j]] === undefined, Sc.actions[a].id + " " + Sc.actions[a].keys[j])
    compare(Sc.keysOf("today").indexOf("Ctrl+H") >= 0, !onMac)
    compare(Sc.keysOf("today").indexOf("Ctrl+Shift+H") >= 0, onMac)
    compare(Sc.keysOf("pin").indexOf("F11") >= 0, !onMac)
    verify(Sc.hit(ev(Qt.Key_P, Qt.ControlModifier | Qt.AltModifier), "pin"))
    compare(Sc.hit(ev(Qt.Key_F, Qt.ControlModifier | Qt.MetaModifier), "pin"), onMac)
    var c = Sc.check("bold", "Ctrl+Q")
    compare(c.ok, !onMac)
    // Cmd+W puts the page away, as a Mac app closes its window; only there.
    compare(Sc.byId.closeWindow !== undefined, onMac)
    if (onMac) verify(Sc.hit(ev(Qt.Key_W, Qt.ControlModifier), "closeWindow"))
    if (onMac) {
      verify(c.reason.indexOf("macOS's own") >= 0, c.reason)
      compare(Sc.show("Ctrl+Super+F"), "Ctrl+Cmd+F")
      verify(!Sc.check("today", "Ctrl+H").ok)
    }
  }

  // Where Longhand is a program of its own, Ctrl+Q quits it (2026-12-09):
  // on a Linux desktop and Windows, never under Omarchy's shell nor on a
  // Mac (Cmd+Q is the app menu's there).
  function test_quit_where_it_is_a_program() {
    var onMac = Qt.platform.os === "osx", onWin = Qt.platform.os === "windows"
    compare(Sc.byId.quit !== undefined, onWin)
    var was = Sc.systemName, had = Sc.actions.length
    Sc.useDesktop("gnome")
    compare(Sc.byId.quit !== undefined, !onMac)
    if (!onMac) {
      verify(Sc.hit(ev(Qt.Key_Q, Qt.ControlModifier), "quit"))
      var c = Sc.check("quit", "Ctrl+Q")
      verify(c.ok, c.reason)
      compare(c.taken.length, 0, c.taken.join(","))
      Sc.useDesktop("kde")
      compare(Sc.actions.filter(function (a) { return a.id === "quit" }).length, 1)
    }
    if (!onWin && !onMac) {
      Sc.actions.splice(had)
      delete Sc.byId.quit
      delete Sc.omarchyKeys.quit
    }
    Sc.desktop = ""
    Sc.systemName = was
  }

  // A Mac's text keys in the note's words (Sc.macText), on any platform
  // with `mac` given.
  function test_mac_text() {
    function said(k, m) {
      var e = ev(k, m)
      var t = Sc.macText(e, true)
      return t === e ? "same" : Sc.fromEvent(t)
    }
    compare(said(Qt.Key_Left, Qt.AltModifier), "Ctrl+Left")
    compare(said(Qt.Key_Right, Qt.AltModifier | Qt.ShiftModifier), "Ctrl+Shift+Right")
    compare(said(Qt.Key_Backspace, Qt.AltModifier), "Ctrl+Backspace")
    compare(said(Qt.Key_Delete, Qt.AltModifier), "Ctrl+Del")
    compare(said(Qt.Key_Left, Qt.ControlModifier), "Home")
    compare(said(Qt.Key_Right, Qt.ControlModifier | Qt.ShiftModifier), "Shift+End")
    compare(said(Qt.Key_Up, Qt.ControlModifier | Qt.ShiftModifier), "Ctrl+Shift+Home")
    compare(said(Qt.Key_Down, Qt.ControlModifier | Qt.ShiftModifier), "Ctrl+Shift+End")
    // Left as they are: Cmd+↑/↓ (the note's ends, an action), Cmd+Opt (the
    // panes, the block), the Control key, plain keys, and Opt+↑/↓ (a line moved).
    compare(said(Qt.Key_Up, Qt.ControlModifier), "same")
    compare(said(Qt.Key_Left, Qt.ControlModifier | Qt.AltModifier), "same")
    compare(said(Qt.Key_Left, Qt.MetaModifier), "same")
    compare(said(Qt.Key_Left, 0), "same")
    compare(said(Qt.Key_Up, Qt.AltModifier), "same")
    compare(said(Qt.Key_B, Qt.ControlModifier), "same")
    // Cmd+⌫ and Cmd+Del: the plain keys, told to take the line's part.
    compare(said(Qt.Key_Backspace, Qt.ControlModifier), "Backspace")
    compare(said(Qt.Key_Delete, Qt.ControlModifier), "Del")
    verify(Sc.macText(ev(Qt.Key_Backspace, Qt.ControlModifier), true).lineDelete)
    verify(!Sc.macText(ev(Qt.Key_Backspace, Qt.AltModifier), true).lineDelete)
    compare(said(Qt.Key_Backspace, Qt.ControlModifier | Qt.ShiftModifier), "same")
    // The Control key's letters, Cocoa's Emacs keys (Qt's Meta there).
    compare(said(Qt.Key_N, Qt.MetaModifier), "Down")
    compare(said(Qt.Key_P, Qt.MetaModifier), "Up")
    compare(said(Qt.Key_F, Qt.MetaModifier), "Right")
    compare(said(Qt.Key_B, Qt.MetaModifier), "Left")
    compare(said(Qt.Key_A, Qt.MetaModifier), "Home")
    compare(said(Qt.Key_E, Qt.MetaModifier | Qt.ShiftModifier), "Shift+End")
    compare(said(Qt.Key_H, Qt.MetaModifier), "Backspace")
    compare(said(Qt.Key_D, Qt.MetaModifier), "Del")
    compare(said(Qt.Key_K, Qt.MetaModifier), "Del")
    verify(Sc.macText(ev(Qt.Key_K, Qt.MetaModifier), true).lineDelete)
    verify(!Sc.macText(ev(Qt.Key_D, Qt.MetaModifier), true).lineDelete)
    compare(said(Qt.Key_X, Qt.MetaModifier), "same")
    compare(said(Qt.Key_N, Qt.MetaModifier | Qt.ControlModifier), "same")
    compare(said(Qt.Key_K, Qt.MetaModifier | Qt.ShiftModifier), "same")
    var e = ev(Qt.Key_Left, Qt.AltModifier)
    compare(Sc.macText(e, false), e, "not on a Mac: the event itself")
    // A Mac's text keys are the text field's own there: no action takes them.
    if (Qt.platform.os === "osx") {
      verify(!Sc.check("bold", "Alt+Left").ok)
      verify(!Sc.check("bold", "Alt+Backspace").ok)
      compare(Sc.show("Ctrl+Alt+Left"), "Cmd+Opt+←")
    }
  }

  // What types (2026-11-29): Option with a character on a Mac (# on a
  // British keyboard, [ ] { } | @ on a German one), AltGr (Ctrl+Alt) with
  // one elsewhere. Cmd and Control never type.
  function test_what_types() {
    function k(key, mods, text) { return { key: key, modifiers: mods || 0, text: text || "" } }
    verify(Sc.types(k(Qt.Key_A, 0, "a"), true))
    verify(Sc.types(k(Qt.Key_A, 0, "a"), false))
    verify(Sc.types(k(Qt.Key_3, Qt.AltModifier, "#"), true))
    verify(Sc.types(k(Qt.Key_5, Qt.AltModifier | Qt.ShiftModifier, "["), true))
    verify(!Sc.types(k(Qt.Key_3, Qt.AltModifier, "#"), false))
    verify(Sc.types(k(Qt.Key_Q, Qt.ControlModifier | Qt.AltModifier, "@"), false))
    verify(!Sc.types(k(Qt.Key_Q, Qt.ControlModifier | Qt.AltModifier, "@"), true))
    verify(!Sc.types(k(Qt.Key_C, Qt.ControlModifier, "c"), true))
    verify(!Sc.types(k(Qt.Key_A, Qt.MetaModifier, "a"), true))
    verify(!Sc.types(k(Qt.Key_Left, Qt.AltModifier, ""), true))
    // On a Mac no default the page reads before the note is on a key
    // Option types with (projectKey, paneFlip, the day's keys…).
    if (Qt.platform.os === "osx") {
      for (var a = 0; a < Sc.actions.length; a++) {
        var act = Sc.actions[a]
        var typed = act.places.some(function (p) { return p === "any" || Sc.typing[p] })
        if (!typed) continue
        for (var j = 0; j < act.keys.length; j++) {
          var parts = act.keys[j].split("+")
          var mods = parts.slice(0, -1).filter(function (m) { return m !== "Shift" })
          var last = parts[parts.length - 1]
          verify(!(mods.length === 1 && mods[0] === "Alt" && (last.length === 1 || last === "Plus" || last === "Space")),
                 act.id + " " + act.keys[j] + " is typed by Option on a Mac")
        }
      }
      verify(!Sc.check("bold", "Alt+B").ok)
      verify(Sc.check("bold", "Alt+B").reason.indexOf("would be typed") >= 0)
      verify(Sc.check("listPage", "Alt+P").ok)            // a list: nothing is typed there
      compare(Sc.projectKeyLabel(3), "Ctrl+Opt+3")
      verify(Sc.hit(ev(Qt.Key_3, Qt.MetaModifier | Qt.AltModifier), "projectKey"))
      verify(!Sc.hit(ev(Qt.Key_3, Qt.MetaModifier), "projectKey"))   // Mission Control's desktop 3
      verify(!Sc.hit(ev(Qt.Key_3, Qt.AltModifier), "projectKey"))
    } else compare(Sc.projectKeyLabel(3), "Alt+3")
    Sc.assign("projectKey", "Ctrl+Alt+5")
    compare(Sc.projectKeyLabel(7), Sc.show("Ctrl+Alt+7"))
    Sc.clear("projectKey")
    compare(Sc.projectKeyLabel(7), "")
  }

  // On a Mac the sheet's search takes a key in the Mac's words, as `show`
  // says them: "ctrl" is the Control key, "cmd" Qt's Ctrl.
  function test_search_in_the_systems_words() {
    if (Qt.platform.os !== "osx") {
      compare(Sc.typedKey("ctrl+alt+p"), "Ctrl+Alt+P")
      return
    }
    compare(Sc.typedKey("cmd+opt+p"), "Ctrl+Alt+P")
    compare(Sc.typedKey("ctrl+opt+="), "Alt+Super+=")
    compare(Sc.typedKey("ctrl+cmd+f"), "Ctrl+Super+F")
    verify(Sc.rows("ctrl+cmd+f").some(function (r) { return r.id === "pin" }))
    verify(Sc.rows("ctrl+opt+3").some(function (r) { return r.id === "projectKey" }))
  }

  function test_moving_a_key() {
    // Ctrl+Shift+K: free (Ctrl+K makes a link since 2026-10-28).
    var c = Sc.assign("bold", "Ctrl+Shift+K")
    verify(c.ok)
    verify(Sc.hit(ev(Qt.Key_K, Qt.ControlModifier | Qt.ShiftModifier), "bold"))
    verify(!Sc.hit(ev(Qt.Key_B, Qt.ControlModifier), "bold"))
    compare(JSON.stringify(Sc.save()), JSON.stringify({ bold: ["Ctrl+Shift+K"] }))
    // Added beside, not in place of.
    Sc.assign("bold", "Ctrl+Alt+B", true)
    compare(Sc.keysOf("bold").join(" "), "Ctrl+Shift+K Ctrl+Alt+B")
    // Back to its own, and the file forgets it.
    Sc.reset("bold")
    compare(Sc.keysOf("bold").join(" "), "Ctrl+B")
    compare(JSON.stringify(Sc.save()), "{}")
  }

  // The rest of the map (2026-10-28): the link, the symbols that are keys
  // in lists, and settings walked as a list.
  function test_the_rest_of_the_map() {
    verify(Sc.hit(ev(Qt.Key_K, Qt.ControlModifier), "link"))
    verify(Sc.hit(ev(Qt.Key_Question, Qt.ShiftModifier), "keysHere"))
    // `#` reaches a project by its letters since 2026-11-17 (plan.md item
    // 19); since 2026-11-22 any letter does, so the lists' letters moved
    // off letters: the tag Ctrl+Enter and a section Shift+Enter (as Ctrl-
    // and Shift-click), the page and week Alt+P and Alt+W, j k the arrows.
    verify(Sc.hit(ev(Qt.Key_NumberSign, Qt.ShiftModifier), "sideReach"))
    verify(Sc.hit(ev(Qt.Key_Return, Qt.ControlModifier), "listTag"))
    verify(Sc.hit(ev(Qt.Key_Return, Qt.ShiftModifier), "listClass"))
    var opt = Qt.platform.os === "osx" ? Qt.ControlModifier | Qt.AltModifier : Qt.AltModifier
    verify(Sc.hit(ev(Qt.Key_P, opt | (Qt.platform.os === "osx" ? Qt.ShiftModifier : 0)), "listPage"))
    verify(Sc.hit(ev(Qt.Key_W, opt), "listWeek"))
    verify(Sc.hit(ev(Qt.Key_A, opt), "listGetAll"))
    verify(Sc.hit(ev(Qt.Key_N, opt), "listAddPaper"))
    verify(!Sc.hit(ev(Qt.Key_T, 0), "listTag"))
    verify(!Sc.hit(ev(Qt.Key_S, 0), "listClass"))
    verify(!Sc.hit(ev(Qt.Key_J, 0), "listDown"))
    verify(!Sc.hit(ev(Qt.Key_K, 0), "listUp"))
    verify(!Sc.hit(ev(Qt.Key_T, 0), "calToday"))
    verify(Sc.hit(ev(Qt.Key_T, Qt.ShiftModifier), "dashNoDate"))
    verify(!Sc.hit(ev(Qt.Key_T, Qt.ShiftModifier), "dashWhen"))
    verify(Sc.hit(ev(Qt.Key_F2, 0), "dashRename"))
    verify(Sc.hit(ev(Qt.Key_Space, 0), "settingsChange"))
    verify(Sc.hit(ev(Qt.Key_Delete, 0), "settingsForget"))
    verify(Sc.hit(ev(Qt.Key_Delete, 0), "notebookForget"))
    // Gone: the settings sheet's own letters.
    compare(Sc.keysOf("settingsSound").length, 0)
    compare(Sc.keysOf("settingsNotebook").length, 0)
    // `?` never in a place you type in.
    verify(!Sc.check("keysHere", "?").taken.length)
    compare(Sc.byId["keysHere"].places.indexOf("note"), -1)
  }

  function test_taking_a_key_another_has() {
    var c = Sc.check("italic", "Ctrl+B")
    verify(c.ok)
    compare(c.taken.join(), "bold")
    Sc.assign("italic", "Ctrl+B")
    compare(Sc.keysOf("bold").length, 0)
    verify(Sc.hit(ev(Qt.Key_B, Qt.ControlModifier), "italic"))
    // The same key in another place is no one's business: Enter in the
    // dashboard and Enter in the calendar never meet.
    compare(Sc.check("dashOpen", "Enter").taken.length, 0)
    // Bold back takes Ctrl+B back from italic.
    compare(Sc.reset("bold").join(), "italic")
    verify(Sc.hit(ev(Qt.Key_B, Qt.ControlModifier), "bold"))
    verify(!Sc.hit(ev(Qt.Key_B, Qt.ControlModifier), "italic"))
  }

  function test_typing_is_kept() {
    // A letter alone would be typed where you write…
    verify(!Sc.check("bold", "K").ok)
    verify(!Sc.check("zoomIn", "Shift+K").ok)
    // …but the dashboard is not written in.
    verify(Sc.check("dashPriority", "J").ok)
    // The text field's own keys are never taken.
    verify(!Sc.check("bold", "Ctrl+C").ok)
    verify(!Sc.check("blockStart", "Up").ok)
    verify(!Sc.check("checkbox", "Enter").ok)
    verify(Sc.check("dashDown", "J").ok)
  }

  function test_hand_written_file() {
    // Ctrl+Shift+I: free. (Ctrl+J was, until it became the agent's pane,
    // read before any key of the note's, 2026-10-21.)
    verify(Sc.check("italic", "Ctrl+Shift+I").ok)
    Sc.load({ bold: "ctrl+k", italic: ["Ctrl+Shift+I", "nonsense"], nothing: ["Ctrl+Q"], code: 3 })
    compare(Sc.keysOf("bold").join(), "Ctrl+K")
    compare(Sc.keysOf("italic").join(), "Ctrl+Shift+I")
    compare(Sc.keysOf("code").join(), Qt.platform.os === "osx" ? "Ctrl+E" : "Ctrl+`,Ctrl+E")
    compare(Sc.save().nothing, undefined)
  }

  function test_rows() {
    var r = Sc.rows("")
    compare(r[0].kind, "head")
    var r2 = Sc.rows("bold")
    compare(r2.length, 2)
    compare(r2[1].id, "bold")
    var r3 = Sc.rows("ctrl+shift+p")
    verify(r3.some(function (x) { return x.id === "private" }))
    var hy = [{ id: "pomoToggle", does: "Pomo toggle", keys: ["Alt+Super+P"], own: ["Alt+Super+P"] }]
    var r4 = Sc.rows("pomo", { owned: false, actions: hy })
    compare(r4[r4.length - 2].kind, "offer")
    compare(r4[r4.length - 1].kind, "fixed")
    compare(r4[r4.length - 1].where, Sc.systemName)   // "Windows" there (2026-11-25)
    var r5 = Sc.rows("pomo", { owned: true, actions: [{ id: "pomoToggle", does: "Pomo toggle", keys: ["Alt+Super+K"], own: ["Alt+Super+P"] }] })
    compare(r5[r5.length - 1].kind, "hypr")
    compare(r5[r5.length - 1].id, "hypr:pomoToggle")
    verify(r5[r5.length - 1].changed)
    verify(!r5.some(function (x) { return x.kind === "offer" }))
    compare(Sc.rows("super+alt+k", { owned: true, actions: [{ id: "pomoToggle", does: "Pomo toggle", keys: ["Alt+Super+K"], own: ["Alt+Super+P"] }] }).length, 2)
  }

  // Reaching a project from the keyboard (plan.md item 19, 2026-11-17).
  function test_reaching_a_project() {
    verify(Sc.hit(ev(Qt.Key_O, Qt.ControlModifier), "switcher"))
    // Alt+digit; on a Mac Control and Option with the digit (Opt+7 types |,
    // Control+7 is Mission Control's seventh desktop).
    var projMod = Qt.platform.os === "osx" ? Qt.MetaModifier | Qt.AltModifier : Qt.AltModifier
    verify(Sc.hit(ev(Qt.Key_7, projMod), "projectKey"))
    verify(!Sc.hit(ev(Qt.Key_0, projMod), "projectKey"))
    verify(Sc.hit(ev(Qt.Key_Backtab, Qt.ShiftModifier), "calProjects"))
    verify(Sc.hit(ev(Qt.Key_Backtab, Qt.ShiftModifier), "listPrev"))
    verify(!Sc.hit(ev(Qt.Key_Backtab, Qt.ShiftModifier), "listBack"))
    verify(Sc.hit(ev(Qt.Key_Tab, 0), "switchDown"))
    // Nothing global takes a key of the switcher's box or the lists'.
    verify(Sc.check("switcher", "Ctrl+O").ok)
    compare(Sc.check("projectKey", "Alt+7").taken, [])
    // Moving projectKey moves all nine digits (1..9) together, and rejects
    // non-digits so the handler's `key - Key_0` never breaks.
    verify(!Sc.check("projectKey", "Ctrl+Shift+P").ok)
    verify(!Sc.check("projectKey", "Ctrl+Alt+0").ok)
    verify(Sc.check("projectKey", "Ctrl+Alt+5").ok)
    var collide = Sc.check("projectKey", "Ctrl+5")
    verify(collide.ok)
    verify(collide.taken.indexOf("pane1") >= 0 && collide.taken.indexOf("pane2") >= 0)
    Sc.assign("projectKey", "Ctrl+Alt+5")
    verify(Sc.hit(ev(Qt.Key_7, Qt.ControlModifier | Qt.AltModifier), "projectKey"))
    verify(!Sc.hit(ev(Qt.Key_7, Qt.AltModifier), "projectKey"))
    var prow = Sc.rows("first second project").filter(function (r) { return r.id === "projectKey" })[0]
    var onMac = Qt.platform.os === "osx"
    compare(prow.keys.join(","), onMac ? "Cmd+Opt+1…9" : "Ctrl+Alt+1…9")
    compare(prow.own.join(","), onMac ? "Ctrl+Opt+1…9" : "Alt+1…9")
    verify(Sc.rows(onMac ? "cmd+opt+7" : "ctrl+alt+7").some(function (r) { return r.id === "projectKey" }))
    Sc.reset("projectKey")
    compare(Sc.rows("first second project").filter(function (r) { return r.id === "projectKey" })[0].keys.join(","), onMac ? "Ctrl+Opt+1…9" : "Alt+1…9")
  }

  function test_clear_count_and_search() {
    Sc.assign("bold", "Ctrl+Shift+K")
    Sc.clear("italic")
    compare(Sc.keysOf("italic").length, 0)
    verify(Sc.isChanged("italic"))
    compare(Sc.countChanged(null), 2)
    var outside = { owned: true, actions: [{ id: "pomoToggle", does: "Pomo toggle", keys: ["Alt+Super+K"], own: ["Alt+Super+P"] }] }
    compare(Sc.countChanged(outside), 3)
    compare(Sc.countChanged({ owned: false, actions: outside.actions }), 2)
    // Multi-word, accent-insensitive, and state-word search.
    verify(Sc.rows("sidebar close").some(function (r) { return r.id === "sidebar" }))
    verify(Sc.rows("bóld").some(function (r) { return r.id === "bold" }))
    var moved = Sc.rows("moved", outside)
    verify(moved.some(function (r) { return r.id === "bold" }))
    verify(moved.some(function (r) { return r.id === "italic" }))
    verify(moved.some(function (r) { return r.id === "hypr:pomoToggle" }))
    var bare = Sc.rows("no key", outside)
    verify(bare.some(function (r) { return r.id === "italic" }))
    verify(!bare.some(function (r) { return r.id === "bold" }))
    // Mention and date-cue typing keeps cursor and deletion keys intact.
    verify(!Sc.check("mentionDown", "Left").ok)
    verify(!Sc.check("mentionDown", "Backspace").ok)
    verify(!Sc.check("cueNext", "Right").ok)
    verify(!Sc.check("cueNext", "Del").ok)
  }
}
