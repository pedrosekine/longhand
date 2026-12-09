import QtQuick
import QtTest
import "../plugin-page"
import "../plugin-page/Rows.js" as Rows
import "../plugin-page/Say.js" as Say
import "../plugin-page/Cites.js" as Cites
import "../plugin-page/Find.js" as Find

// The page's editor, driven by keys, offscreen.
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_editor.qml
Item {
  id: top
  width: 600
  height: 800

  NoteEditor {
    id: ed
    width: 560
    height: implicitHeight
    textSize: 16
    fontFamily: Qt.platform.os === "osx" ? "Menlo" : "monospace"   // so "the same place on the next line" is a column
  }

  // Somewhere else the keys can be: another pane's box.
  TextInput { id: elsewhere; y: 790; width: 100; height: 10 }
  // A closed sheet's key catcher: hidden, and holding the keys.
  Item { id: closedSheet; visible: false }
  // A note not read yet: no lines.
  Component {
    id: unreadEditor
    NoteEditor { width: 560; height: implicitHeight; textSize: 16; fontFamily: Qt.platform.os === "osx" ? "Menlo" : "monospace" }
  }

  SignalSpy { id: kept; target: ed; signalName: "cueDismissed" }
  SignalSpy { id: carried; target: ed; signalName: "declineCarried" }
  SignalSpy { id: stayed; target: ed; signalName: "privateKept" }
  SignalSpy { id: pillClicked; target: ed; signalName: "datePillClicked" }
  SignalSpy { id: linkHit; target: ed; signalName: "linkActivated" }
  SignalSpy { id: rowMenu; target: ed; signalName: "rowMenuAsked" }  // What shows of a long note: the page's Flickable, 200 px tall.
  Flickable { id: shown; x: 595; width: 5; height: 200; contentHeight: ed.height }

  TestCase {
    name: "NoteEditor"
    when: windowShown

    // A Mac's own text keys (Shortcuts.js macText, macDefaults): a word is
    // Opt there, and the block's edges Cmd+Opt; Ctrl (Cmd) goes to the
    // line's and the note's ends.
    readonly property bool mac: Qt.platform.os === "osx"
    readonly property int wordMod: mac ? Qt.AltModifier : Qt.ControlModifier
    readonly property int blockMod: mac ? (Qt.ControlModifier | Qt.AltModifier) : Qt.ControlModifier

    // A test that sets the page's leading gives it back even when it
    // fails, so one failure is not four.
    function cleanup() { ed.leading = 0 }

    function focused() { return ed.rowItem(ed.focusedRow).field }

    function start(t, pos) {
      ed.load(t)
      ed.setCursor(pos === undefined ? t.length : pos, true)
      verify(ed.hasFocus, "note has focus")
    }

    function type(s) {
      for (var i = 0; i < s.length; i++) keyClick(s.charAt(i))
    }

    function test_rows_lift_markdown() {
      var r = Rows.derive("\n# Title\n- [ ] read ch.7\n\t- [x] sub\n1. one\n> [!private] secret\n> more\npara")
      compare(r[0].lead, true)
      compare(r[1].kind, "heading"); compare(r[1].body, "Title"); compare(r[1].headingLevel, 1)
      compare(r[2].kind, "task"); compare(r[2].body, "read ch.7"); compare(r[2].checked, false)
      compare(r[3].kind, "task"); compare(r[3].checked, true); compare(r[3].level, 1)
      compare(r[4].kind, "ordered"); compare(r[4].ordinal, "1.")
      compare(r[5].kind, "calloutHead"); compare(r[5].callout, "private"); compare(r[5].body, "secret"); compare(r[5].priv, true)
      compare(r[6].kind, "quote"); compare(r[6].priv, true); compare(r[6].body, "more")
      compare(r[7].kind, "plain")
      compare(r[1].space, 0)      // the first text, under the leading blank
      compare(r[2].space, 0.35)   // under a heading
      compare(r[4].space, 0.25)   // the next item of a list
      compare(r[6].space, 0)      // a callout's next line
      compare(r[7].space, 0.5)    // a paragraph after it
    }

    // Cancelled is closed, not done (2026-11-15): grey with a dash, never
    // the tick's colour and mark.
    function test_a_cancelled_box_is_not_drawn_done() {
      ed.checkColor = "green"
      ed.load("- [x] done\n- [-] dropped ❌ 2026-11-15")
      var done = findChild(ed.rowItem(0), "box"), dropped = findChild(ed.rowItem(1), "box")
      verify(Qt.colorEqual(done.color, "green"), "a done box: the tick's colour")
      verify(Qt.colorEqual(dropped.color, ed.cancelColor) && !Qt.colorEqual(dropped.color, "green"), "a cancelled one: grey")
      compare([findChild(done, "tick").text, findChild(dropped, "tick").text], ["✓", "–"])
      ed.checkColor = ed.dim
    }

    // A box ticked by a click is the same green as one ticked with
    // Ctrl+L: under the pointer its edge turns the accent, its fill never
    // does, and once the pointer goes it is lit no more (2026-11-24: the
    // box asked its own area, which hears the click but not the hover, and
    // stayed filled with the accent).
    function test_a_clicked_box_keeps_the_tick_colour() {
      ed.checkColor = "green"
      ed.accent = "orange"
      ed.load("- [ ] read ch.7
after")
      var box = findChild(ed.rowItem(0), "box")
      tryVerify(function () { return box.visible && box.width > 0 })
      mouseMove(top, 590, 790)
      mouseMove(box, box.width / 2, box.height / 2)
      tryCompare(box, "lit", true)
      verify(Qt.colorEqual(box.border.color, "orange") && box.border.width > 0, "an open box under the pointer: an accent edge")
      mouseClick(box, box.width / 2, box.height / 2)
      tryVerify(function () { return ed.rows[0].checked })
      box = findChild(ed.rowItem(0), "box")
      verify(Qt.colorEqual(box.color, "green"), "ticked by a click, the pointer still on it: the tick's colour (" + box.color + ")")
      verify(box.lit && Qt.colorEqual(box.border.color, "orange") && box.border.width > 0, "…with the accent edge round it")
      var after = ed.rowItem(1)
      mouseMove(ed, after.field.x + 20, after.y + after.height / 2)
      tryCompare(box, "lit", false)
      verify(Qt.colorEqual(box.color, "green") && box.border.width === 0, "the pointer gone: the plain ticked box")
      ed.checkColor = ed.dim
      ed.accent = "orange"
    }

    function test_vertical_rhythm() {
      var r = Rows.derive("para one\npara two\n\n\n## Section\n- a\n\n# Top\ntext\n\nmore")
      compare(r[1].space, 0.25)                    // the next line of text
      compare(r[2].space, 0.25); compare(r[3].space, 0.25)   // blank lines: each a line of a paragraph, its air included
      compare(r[4].space, 1.4)                     // a heading: its own space, whatever blank lines are above it (2026-12-05)
      compare(r[5].space, 0.35)                    // under it
      compare(r[7].space, 2.0)                     // H1 after a list and a blank
      compare(r[8].space, 0.35)
      compare(r[10].space, 0.25)                   // text after a blank: as without it, the blank line on top
    }

    // Every blank line is one line's height, the first as much as the
    // fifth, with the cursor on it or not (2026-12-05): each Enter moves the
    // cursor down by the same step, and the lines below it too.
    function test_each_enter_moves_down_one_line() {
      start("Some words", 10)
      var ys = [ed.cursorRect.y]
      for (var k = 0; k < 4; k++) {
        keyClick(Qt.Key_Return)
        ys.push(ed.cursorRect.y)
      }
      var step = ys[1] - ys[0]
      verify(step > 10, "a line's step (" + step + ")")
      for (k = 1; k < ys.length; k++) compare(ys[k] - ys[k - 1], step, "Enter " + k)
      for (k = 0; k < 4; k++) {
        var y = ed.cursorRect.y
        keyClick(Qt.Key_Backspace)
        compare(y - ed.cursorRect.y, step, "Backspace " + (k + 1))
      }
      compare(ed.text, "Some words")
    }

    // With the page's leading, an empty line is still as tall as a written
    // one: Qt draws an empty paragraph without its line-height, so it was a
    // quarter shorter and grew under the first letter typed (2026-12-05).
    function test_an_empty_line_is_as_tall_as_a_written_one() {
      ed.leading = 1.6
      ed.load("one\n\nthree")
      tryVerify(function () { return ed.rowItem(2).field.height > 20 })
      compare(ed.rowItem(1).height, ed.rowItem(2).height)
      ed.leading = 0
    }

    // The same for a line with only its mark (2026-12-08, Pedro's video): a
    // new bullet was drawn as an empty paragraph, short, and the first
    // letter typed on it pushed every line below down. Every kind of line
    // that has a mark and no words yet is as tall as it is once written.
    function test_the_first_letter_on_an_empty_item_moves_nothing() {
      ed.leading = 1.6
      var marks = ["- ", "- [ ] ", "1. ", "> ", "# ", "## ", "  - "]
      for (var k = 0; k < marks.length; k++) {
        var t = "- one\n" + marks[k] + "\nbelow"
        start(t, ("- one\n" + marks[k]).length)
        tryVerify(function () { return ed.rowItem(2).field.height > 20 })
        var y = ed.rowItem(2).y
        type("a")
        compare(ed.text, "- one\n" + marks[k] + "a\nbelow")
        compare(ed.rowItem(2).y, y, "'" + marks[k] + "': the line below stays")
        keyClick(Qt.Key_Backspace)
        compare(ed.rowItem(2).y, y, "'" + marks[k] + "': and stays as the letter goes")
      }
      ed.leading = 0
    }

    // A blank line before a heading moves it down by a line, every one.
    function test_each_blank_line_before_a_heading_shows() {
      var tops = []
      for (var k = 0; k < 3; k++) {
        ed.load("Some words\n" + "\n".repeat(k) + "## Next")
        tops.push(ed.rowItem(k + 1).y)
      }
      verify(tops[1] - tops[0] > 10, "one blank line moves it (" + (tops[1] - tops[0]) + ")")
      compare(tops[2] - tops[1], tops[1] - tops[0])
    }

    // An edit inside one line is read as that line alone (Rows.edited,
    // 2026-12-09): whatever the edit, the rows are what reading the whole
    // note again gives. Many notes, many edits, every row's every field.
    function test_an_edit_in_one_line_reads_as_the_whole_note() {
      var kinds = ["# Title", "## Section", "words of a paragraph", "more words", "", "", "  ", "- a bullet", "\t- nested",
                   "- [ ] a task by fri", "- [x] done ✅ 2026-11-02", "- [ ] due 📅 2026-12-20 ^d7", "1. one", "2. two",
                   "> a quote", "> [!private] secret", "> more", "> - [ ] in a quote", "```", "code # not", "~~~",
                   "| a | b |", "|---|---|", "| 1 | 2 |", "![[pic.png]]", "---", "title: x", "  indented words", "#tag line",
                   "* star", ">", "- ", "|x|"]
      var seed = 7
      var rnd = function (n) { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n }
      var chars = ["a", " ", "#", "-", ">", "`", "|", "[", "]", "x", "*", "1", ".", "\t", "!", ":"]
      var same = function (x, y) {
        var ks = {}
        for (var k in x) ks[k] = true
        for (k in y) ks[k] = true
        for (k in ks) if (x[k] !== y[k]) return k
        return ""
      }
      var quick = 0
      for (var n = 0; n < 60; n++) {
        var lines = []
        for (var l = 0; l < 4 + rnd(20); l++) lines.push(kinds[rnd(kinds.length)])
        var text = lines.join("\n")
        for (var e = 0; e < 25; e++) {
          var prev = Rows.derive(text)
          var at = rnd(lines.length), line = lines[at], pos = rnd(line.length + 1)
          var how = rnd(4)
          if (how === 0 && line.length > 0) line = line.substring(0, pos) + line.substring(pos + 1)
          else if (how === 3) line = kinds[rnd(kinds.length)]
          else line = line.substring(0, pos) + chars[rnd(chars.length)] + line.substring(pos)
          lines[at] = line
          text = lines.join("\n")
          var got = Rows.derive(text, prev), want = Rows.derive(text)
          if (got.length && got[0] === prev[0] && at > 0) quick++
          compare(got.length, want.length, JSON.stringify(text))
          for (var r = 0; r < want.length; r++) {
            var diff = same(got[r], want[r])
            compare(diff, "", "row " + r + " of " + JSON.stringify(text) + ": " + diff + " " + (got[r] || {})[diff] + " vs " + want[r][diff])
          }
        }
      }
      verify(quick > 300, "most edits read one line (" + quick + ")")
    }

    // As the editor reads them (2026-12-09): each edit's rows from the
    // last edit's, whatever path each took, the lines after an edit moved
    // where they are. A long run of edits, lines added and taken away
    // between, still gives what reading the whole note again gives; the
    // rows before the edit are the very same objects.
    function test_edits_one_after_another_read_as_the_whole_note() {
      var kinds = ["# Title", "words of a paragraph", "", "- a bullet", "\t- nested", "- [ ] a task by fri",
                   "- [ ] due 📅 2026-12-20 ^d7", "1. one", "> a quote", "> [!private] secret", "> more", "```",
                   "| a | b |", "|---|---|", "---", "  indented words", "* star"]
      var seed = 19
      var rnd = function (n) { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n }
      var chars = ["a", " ", "é", "📅", "-", ">", "|", "[", "]", "x", "1", "."]
      var same = function (x, y) {
        var ks = {}
        for (var k in x) ks[k] = true
        for (k in y) ks[k] = true
        for (k in ks) if (x[k] !== y[k]) return k
        return ""
      }
      var quick = 0
      for (var n = 0; n < 20; n++) {
        var lines = []
        for (var l = 0; l < 5 + rnd(30); l++) lines.push(kinds[rnd(kinds.length)])
        var rows = Rows.derive(lines.join("\n"))
        for (var e = 0; e < 60; e++) {
          var at = rnd(lines.length), line = lines[at], pos = rnd(line.length + 1), how = rnd(10)
          if (how === 0) lines.splice(at, 0, kinds[rnd(kinds.length)])
          else if (how === 1 && lines.length > 1) lines.splice(at, 1)
          else if (how === 2 && line.length > 0) lines[at] = line.substring(0, pos) + line.substring(pos + 1)
          else lines[at] = line.substring(0, pos) + chars[rnd(chars.length)] + line.substring(pos)
          var text = lines.join("\n")
          var before = rows.slice(0, at)
          var got = Rows.derive(text, rows), want = Rows.derive(text)
          if (got.changed) {
            quick++
            for (var b = 0; b < before.length; b++) verify(got[b] === before[b], "row " + b + " kept")
          }
          compare(got.length, want.length, JSON.stringify(text))
          for (var r = 0; r < want.length; r++) {
            var diff = same(got[r], want[r])
            compare(diff, "", "row " + r + " of " + JSON.stringify(text) + ": " + diff + " " + (got[r] || {})[diff] + " vs " + want[r][diff])
          }
          rows = got
        }
      }
      verify(quick > 400, "most edits read one line (" + quick + ")")
    }

    function test_fence_keeps_markdown() {
      var r = Rows.derive("```\n# not a heading\n```\n# heading")
      compare(r[1].kind, "code"); compare(r[1].body, "# not a heading")
      compare(r[3].kind, "heading")
    }

    function test_load_shows_bodies_only() {
      start("\n- [ ] read ch.7")
      compare(ed.rowItem(1).field.text, "read ch.7")
      compare(focused().cursorPosition, 9)
    }

    // Opening a shorter note must not leave the focused row pointing past
    // the end: everything that reads it (the drawn cursor, paste and Enter
    // over a selection) would quietly stop working.
    function test_a_shorter_note_drops_a_dangling_focus() {
      start("\nline one\nline two\nline three\nline four")
      verify(ed.focusedRow >= 3, "the cursor is on a late row (" + ed.focusedRow + ")")
      ed.load("\nshort")
      verify(ed.focusedRow < ed.rows.length, "focused row is inside the note (" + ed.focusedRow + "/" + ed.rows.length + ")")
      ed.setCursor(ed.length, true)
      compare(ed.rowItem(ed.focusedRow).field.text, "short")
    }

    // A note changed on disk (the agent, Syncthing, the check) can rebuild
    // the line the keys were in. A line must still hold them, or every
    // shortcut goes deaf until a click (2026-11-17).
    function test_a_reload_keeps_the_keys_in_the_note() {
      start("\nline one\nline two\nline three\nline four")
      ed.load("\nline one")
      verify(ed.hasFocus, "a line still holds the keys")
      verify(ed.focusedRow < ed.rows.length, "and it is in the note")
      type("!")
      compare(ed.text, "\nline one!")
    }

    // But a reload never takes the keys from somewhere else.
    function test_a_reload_leaves_the_keys_where_they_were() {
      start("\nline one\nline two")
      elsewhere.forceActiveFocus()
      verify(!ed.holdsFocus(), "the box has them")
      ed.load("\nline one")
      verify(elsewhere.activeFocus, "and keeps them")
      verify(!ed.hasFocus)
    }

    // The page's first open asks for the keys before its note is read
    // (2026-11-24): the ask is owed, and paid when the lines come — out of
    // a closed sheet's catcher, which held them, and the person's typing
    // went into hidden settings.
    function test_keys_asked_for_before_the_note_is_read_come_with_it() {
      var unread = createTemporaryObject(unreadEditor, top)
      closedSheet.forceActiveFocus()
      unread.focusNote()
      verify(!unread.holdsFocus(), "no line yet to hold them")
      unread.load("\nfirst words")
      verify(unread.hasFocus, "the note has the keys once it is read")
      verify(!closedSheet.activeFocus, "and the hidden catcher has let go")
      type("!")
      compare(unread.text, "\nfirst words!")
    }

    // …unless something shown was given them meanwhile.
    function test_an_owed_ask_never_takes_the_keys_from_something_shown() {
      var unread = createTemporaryObject(unreadEditor, top)
      unread.focusNote()
      elsewhere.forceActiveFocus()
      unread.load("\nfirst words")
      verify(elsewhere.activeFocus, "the box keeps them")
      verify(!unread.holdsFocus())
    }

    // Emphasis writes the markers the file keeps; nothing is drawn styled.
    function test_bold_wraps_the_selection() {
      start("\nread chapter seven")
      ed.selectSpan(6, 13)                       // "chapter"
      ed.emphasise("**")
      compare(ed.text, "\nread **chapter** seven")
      compare(ed.selStart, 8); compare(ed.selEnd, 15)
    }

    function test_bold_takes_the_word_under_the_cursor() {
      start("\nread chapter seven", 9)          // inside "chapter"
      ed.emphasise("**")
      compare(ed.text, "\nread **chapter** seven")
    }

    function test_bold_again_takes_it_off() {
      start("\nread **chapter** seven", 11)     // inside the bold word
      ed.emphasise("**")
      compare(ed.text, "\nread chapter seven")
    }

    function test_markers_around_a_selection_come_off() {
      start("\nread **chapter** seven")
      ed.selectSpan(8, 15)                       // just the word, markers outside
      ed.emphasise("**")
      compare(ed.text, "\nread chapter seven")
    }

    function test_italic_on_a_bold_word_adds_a_pair() {
      start("\nread **chapter** seven", 11)
      ed.emphasise("*")
      compare(ed.text, "\nread ***chapter*** seven")
    }

    function test_emphasis_on_nothing_stands_inside_the_pair() {
      start("\n")
      ed.emphasise("**")
      compare(ed.text, "\n****")
      compare(ed.cursorPosition, 3)
    }

    function test_code_and_strike_use_their_own_markers() {
      start("\npomo status today", 8)          // inside "status"
      ed.emphasise("`")
      compare(ed.text, "\npomo `status` today")
      ed.selectSpan(17, 17)                    // the cursor inside "today", nothing selected
      ed.emphasise("~~")
      compare(ed.text, "\npomo `status` ~~today~~")
    }

    // Wrapping leaves the words selected, so a second marker nests around
    // the first — the same keystrokes a writer would use for bold italic.
    function test_a_second_marker_nests_around_the_selection() {
      start("\nread chapter seven", 9)
      ed.emphasise("*")
      compare(ed.text, "\nread *chapter* seven")
      ed.emphasise("**")
      compare(ed.text, "\nread ***chapter*** seven")
    }

    // Emphasis is drawn, not shown: the row becomes rich text whose plain
    // text is still the line's body, so every offset the editor counts on
    // stays where it was.
    function test_an_emphasised_row_is_drawn_rich() {
      start("\nread **chapter** seven", 1)
      var item = ed.rowItem(1)
      compare(item.rich, true)
      compare(item.field.textFormat, TextEdit.RichText)
      compare(item.plain(), "read **chapter** seven")
      compare(item.field.length, 22)
    }

    function test_a_row_without_emphasis_stays_plain() {
      start("\nread chapter seven", 1)
      var item = ed.rowItem(1)
      compare(item.rich, false)
      compare(item.field.textFormat, TextEdit.PlainText)
    }

    // With a leading (2026-11-19, the page's 1.6), prose is drawn as rich
    // text so it can have one; what is written is the same characters, and
    // a wrapped line sits at the leading, a code row at its own.
    function test_a_leading_draws_prose_rich_and_writes_plain() {
      ed.leading = 1.6
      try {
        start("\nread chapter seven\n```\ncode\n```", 1 + "read chapter".length)
        var item = ed.rowItem(1)
        compare(item.rich, false, "no emphasis")
        compare(item.field.textFormat, TextEdit.RichText)
        verify(item.leadPct > 100, "a line-height is asked for: " + item.leadPct)
        compare(item.plain(), "read chapter seven")
        compare(ed.rowItem(3).field.textFormat, TextEdit.PlainText, "code keeps plain text")
        type(" <b>&")
        compare(ed.text, "\nread chapter <b>& seven\n```\ncode\n```", "typed as characters, never as markup")
        compare(item.plain(), "read chapter <b>& seven")
        var one = item.field.height
        ed.load("\n" + "a long line of prose that has to wrap onto a second line here ".repeat(3))
        var two = ed.rowItem(1).field.height
        verify(two > 2 * 1.5 * ed.textSize, "two lines at the leading: " + two + " (one was " + one + ")")
      } finally {
        ed.leading = 0
      }
    }

    // What is drawn: a pair holding nothing is markers with no job, and
    // markers with no job are shown. The keys never leave one — see the
    // deletion tests below — but a note written elsewhere can.
    function test_breaking_a_pair_shows_it_again() {
      start("\nread **chapter** seven")
      compare(ed.rowItem(1).rich, true)
      ed.remove(ed.text.length - 7, ed.text.length - 6)   // one star of the closer
      compare(ed.text, "\nread **chapter* seven")
      compare(ed.rowItem(1).rich, false)
    }

    function test_typing_into_a_drawn_row_writes_through() {
      start("\nread **chapter** seven")
      type(" twice")
      compare(ed.text, "\nread **chapter** seven twice")
      compare(ed.rowItem(1).plain(), "read **chapter** seven twice")
    }

    // Ctrl+B on a word and the row turns rich under the cursor, which must
    // stay where the student left it.
    function test_the_cursor_holds_while_the_row_turns_rich() {
      start("\nread chapter seven", 9)
      ed.emphasise("**")
      compare(ed.text, "\nread **chapter** seven")
      compare(ed.rowItem(1).rich, true)
      ed.clearSelection()                        // wrapping left the words selected
      ed.setCursor(ed.text.length, true)
      type("!")
      compare(ed.text, "\nread **chapter** seven!")
    }

    // ---------------------------------------------------------- the cursor
    //
    // A pair of markers drawn to nothing is one thing to the cursor: it
    // never stands inside one, crosses a whole run in one press, and
    // Backspace takes the letter beyond it rather than the marker.

    function test_backspace_takes_the_letter_not_the_marker_data() {
      return [
        { body: "a **bold**", after: "a **bol**" },
        { body: "a *it*", after: "a *i*" },
        { body: "a ~~gone~~", after: "a ~~gon~~" },
        { body: "a ***both***", after: "a ***bot***" }
      ]
    }

    function test_backspace_takes_the_letter_not_the_marker(row) {
      start("\n" + row.body)
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n" + row.after)
      compare(ed.rowItem(1).rich, true, "and it is still drawn")
    }

    // Emptying an emphasis takes the emphasis with it, so the student is
    // never left looking at a `**` they did not type. It cascades through
    // bold italic.
    function test_emptying_an_emphasis_takes_the_pair_data() {
      return [
        { body: "a **b** c", after: "a  c" },
        { body: "a *i* c", after: "a  c" },
        { body: "a `x` c", after: "a  c" },
        { body: "a ~~z~~ c", after: "a  c" },
        { body: "a ***b*** c", after: "a  c" }
      ]
    }

    function test_emptying_an_emphasis_takes_the_pair(row) {
      start("\n" + row.body, 1 + row.body.indexOf(" c"))
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n" + row.after)
    }

    // Deleting forward from inside the words takes what is past the
    // markers, never one of them.
    function test_delete_forward_steps_over_the_markers() {
      start("\na **bold** c", 1 + 8)        // after the "d", inside the bold
      keyClick(Qt.Key_Delete)
      compare(ed.text, "\na **bold**c")
    }

    // An emoji is two UTF-16 halves, and a line with emphasis, a link or a
    // citation steps its own keys (emphKey): they took one half, and the
    // other was saved (2026-12-09, the review). As on a plain line now.
    function test_an_emoji_is_one_character_on_a_line_with_emphasis_data() {
      return [
        { tag: "plain", lead: "a b " },
        { tag: "bold", lead: "a **b** " }
      ]
    }
    function test_an_emoji_is_one_character_on_a_line_with_emphasis(row) {
      var t = "\n" + row.lead + "🎉x"
      start(t, t.length - 1)                // after the emoji
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n" + row.lead + "x")
      start(t, t.length - 3)                // before it
      keyClick(Qt.Key_Delete)
      compare(ed.text, "\n" + row.lead + "x")
      start(t, t.length - 1)
      keyClick(Qt.Key_Left)
      keyClick("z")
      compare(ed.text, "\n" + row.lead + "z🎉x")
      // Across lines selected, Shift+← takes the emoji whole too.
      start("\n" + row.lead + "🎉\nnext", 1)
      ed.selectSpan(ed.rows[2].start + 2, ed.rows[1].bodyEnd)
      verify(ed.spanning)
      keyClick(Qt.Key_Left, Qt.ShiftModifier)
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n" + row.lead + "xt")
    }
    // What a step crosses: the arrows and Delete a whole cluster (a flag,
    // emoji joined by ZWJ, an accent typed after its letter), Backspace a
    // code point, as Qt's own field does.
    function test_a_character_step() {
      var fam = "\ud83d\udc69\u200d\ud83d\udc69\u200d\ud83d\udc67", flag = "\ud83c\udde7\ud83c\uddf7", acc = "e\u0301", vs = "\u2764\ufe0f"
      compare(ed.charStep("a" + fam + "b", 1, 1, true), 1 + fam.length)
      compare(ed.charStep("a" + fam + "b", 1 + fam.length, -1, true), 1)
      compare(ed.charStep(flag + flag, 0, 1, true), 4)
      compare(ed.charStep(flag + flag, 8, -1, true), 4)
      compare(ed.charStep(acc + "x", 0, 1, true), 2)
      compare(ed.charStep(vs + "x", 0, 1, true), 2)
      compare(ed.charStep("a🎉", 3, -1, false), 1)
      compare(ed.charStep("a" + fam, 1 + fam.length, -1, false), 1 + fam.length - 2)
      compare(ed.charStep("ab", 1, -1, false), 0)
      compare(ed.charStep("ab", 2, 1, true), 2)
      compare(ed.charStep("ab", 0, -1, true), 0)
      // Cluster by cluster, a bold line's Delete takes the family whole.
      start("\na **b** " + fam + "x", 1 + 8)
      keyClick(Qt.Key_Delete)
      compare(ed.text, "\na **b** x")
    }

    function test_the_cursor_crosses_a_run_in_one_press() {
      start("\na **b** c", 1 + 1)           // after the "a"
      var seen = []
      for (var i = 0; i < 4; i++) { keyClick(Qt.Key_Right); seen.push(ed.cursorPosition) }
      // One place between two letters, right after the left one (Google
      // Docs' rule, 2026-11-27): after the space (before the markers), after
      // the b (before its closing markers), after the next space, the end.
      compare(JSON.stringify(seen), "[3,6,9,10]")
      for (var j = 0; j < 4; j++) keyClick(Qt.Key_Left)
      compare(ed.cursorPosition, 2)
    }

    // Shift+Right out of the words selects the word, not half a marker, so
    // the key takes the emphasis off what it drew.
    function test_selecting_the_drawn_word_then_the_key_unwraps_it() {
      start("\na **bold** c", 1 + 4)        // before the "b": outside its markers now
      for (var i = 0; i < 4; i++) keyClick(Qt.Key_Right, Qt.ShiftModifier)
      compare(focused().selectedText, "**bold", "the opening markers come with it; they are drawn as nothing")
      keyClick(Qt.Key_C, Qt.ControlModifier)
      compare(ed.pasteText(), "bold", "copied: the word, not a stray **")
      ed.emphasise("**")
      compare(ed.text, "\na bold c")
    }

    // …and deleting that selection takes the markers with it.
    function test_deleting_the_drawn_word_takes_the_markers() {
      start("\na **bold** c", 1 + 4)
      for (var i = 0; i < 4; i++) keyClick(Qt.Key_Right, Qt.ShiftModifier)
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\na  c")
    }

    // Ctrl+Backspace takes the word, and with it the emphasis that held
    // only that word — never the markers on their own. A space left against
    // a marker goes too: `**two **` is not emphasis to markdown, so the
    // pair would come back for a space nobody can see.
    function test_ctrl_backspace_takes_the_word_and_its_emphasis() {
      start("\na **bold** c", 1 + 10)      // the end of the bold word
      keyClick(Qt.Key_Backspace, wordMod)
      compare(ed.text, "\na  c")
    }

    function test_ctrl_backspace_leaves_a_longer_emphasis_standing() {
      start("\na **two words** c", 1 + 15)
      keyClick(Qt.Key_Backspace, wordMod)
      compare(ed.text, "\na **two** c")
      compare(ed.rowItem(1).rich, true)
    }

    function test_deleting_the_last_word_of_an_emphasis_by_selection() {
      start("\na **two words** c", 1 + 8)     // before "words"
      for (var i = 0; i < 5; i++) keyClick(Qt.Key_Right, Qt.ShiftModifier)
      compare(focused().selectedText, "words")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\na **two** c")
    }

    // The one pair you do see: the key pressed with nothing to wrap writes
    // an empty one and stands inside it, which is the only signal that the
    // next letters will be bold. The first letter takes it away.
    function test_the_empty_pair_is_visible_until_it_holds_something() {
      start("\nwrite here ")
      ed.emphasise("**")
      compare(ed.text, "\nwrite here ****")
      compare(ed.rowItem(1).rich, false, "nothing to draw yet")
      compare(ed.cursorPosition, 14)
      type("x")
      compare(ed.text, "\nwrite here **x**")
      compare(ed.rowItem(1).rich, true)
    }

    // A line that begins with emphasis can still be written before, and
    // Backspace there still drops the line's kind rather than a marker.
    function test_a_line_that_begins_with_emphasis() {
      start("\n- **bold** item", 1 + 0)     // the body's own start
      compare(ed.rows[1].kind, "bullet")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n**bold** item")
      compare(ed.rows[1].kind, "plain")
    }

    // A row drawn rich, the cursor in its hidden marker, then plain: the
    // words kept the marker's one-pixel format and the line was two pixels
    // high (2026-12-09, found by the lit-date test running after this one).
    function test_a_row_drawn_rich_then_plain_keeps_its_height() {
      start("\n**bold** item", 1)
      var tall = ed.rowItem(1).field.contentHeight
      ed.load("\nessay")
      compare(ed.rowItem(1).field.textFormat, TextEdit.PlainText)
      verify(ed.rowItem(1).field.contentHeight >= tall - 1, ed.rowItem(1).field.contentHeight + " < " + tall)
    }

    function test_a_code_line_keeps_its_markdown() {
      start("\n```\na **b** c\n```")
      compare(ed.rows[2].kind, "code")
      compare(ed.rowItem(2).rich, false)
    }

    // Enter in a block of code keeps the line's indentation (2026-12-09),
    // as far as the cursor; inside a quote, the quote too.
    function test_enter_in_code_keeps_the_indentation() {
      start("```\nif x:\n    y = 1\n```", "```\nif x:\n    y = 1".length)
      keyClick(Qt.Key_Return)
      compare(JSON.stringify(ed.text), JSON.stringify("```\nif x:\n    y = 1\n    \n```"))
      start("```\n\tdeep\n```", "```\n\tdeep".length)
      keyClick(Qt.Key_Return, Qt.ShiftModifier)
      compare(JSON.stringify(ed.text), JSON.stringify("```\n\tdeep\n\t\n```"), "Shift+Enter too")
      start("> ```\n>   a\n> ```", "> ```\n>   a".length)
      keyClick(Qt.Key_Return)
      compare(JSON.stringify(ed.text), JSON.stringify("> ```\n>   a\n>   \n> ```"))
      start("```\n  ab\n```", "```\n ".length)
      keyClick(Qt.Key_Return)
      compare(JSON.stringify(ed.text), JSON.stringify("```\n \n  ab\n```"), "only the indentation before the cursor")
    }

    function test_typing_writes_through() {
      start("\nhello")
      type(" world")
      compare(ed.text, "\nhello world")
    }

    function test_typing_markdown_lifts_it() {
      start("\n")
      type("# Plan")
      compare(ed.text, "\n# Plan")
      compare(ed.rows[1].kind, "heading")
      compare(focused().text, "Plan")
      compare(focused().cursorPosition, 4)
    }

    function test_checkbox_shorthand() {
      start("\n")
      type("- [] read")   // the space after the box is already there
      compare(ed.text, "\n- [ ] read")
      compare(focused().text, "read")
      start("\n")
      type("[] go")
      compare(ed.text, "\n- [ ] go")
    }

    function test_enter_continues_list_and_leaves_it() {
      var left = -1
      var conn = function (i) { left = i }
      ed.listLeft.connect(conn)
      start("\n- [x] one")
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- [x] one\n- [ ] ")
      compare(ed.rows[2].kind, "task")
      compare(ed.focusedRow, 2)
      type("two")
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- [x] one\n- [ ] two\n")
      compare(left, 3)
      ed.listLeft.disconnect(conn)
    }

    // Formatting inside a quote or a callout (2026-10-27): a line read in
    // layers — the quote's `> `, then a line of its own.
    function test_a_box_inside_a_callout_is_a_box() {
      start("> [!private]\n> - [ ] call mum\n> - a bullet\n> ## Tonight\n> > deeper")
      compare(ed.rows[1].kind, "task")
      compare(ed.rows[1].body, "call mum")
      compare(ed.rows[2].kind, "bullet")
      compare(ed.rows[3].kind, "heading")
      compare(ed.rows[4].kind, "quote")
      compare(ed.rows[4].quoteDepth, 2)
      compare(ed.rows[4].body, "deeper")
    }

    function test_enter_inside_a_callout_carries_the_quote_and_the_box() {
      start("> [!private]\n> - [ ] one")
      keyClick(Qt.Key_Return)
      compare(ed.text, "> [!private]\n> - [ ] one\n> - [ ] ")
      keyClick(Qt.Key_Return)
      compare(ed.text, "> [!private]\n> - [ ] one\n> ", "an empty item leaves the list, not the quote")
      keyClick(Qt.Key_Return)
      compare(ed.text, "> [!private]\n> - [ ] one\n\n", "then an empty quote line leaves the quote, a blank line between")
      compare(ed.cursorPosition, ed.text.length, "…the cursor on a line of its own below it")
    }

    // In a private block (2026-11-13): Enter after a heading stays in the
    // block; an empty line with more of the block below is a line of it;
    // leaving uses the blank line already there.
    function test_enter_after_a_heading_in_a_callout_stays_in_it() {
      start("> [!private]\n> # Tonight")
      keyClick(Qt.Key_Return)
      compare(ed.text, "> [!private]\n> # Tonight\n> ")
      compare(ed.rows[2].priv, true)
    }

    function test_an_empty_line_inside_a_callout_does_not_split_it() {
      start("> [!private]\n> one\n> \n> two", "> [!private]\n> one\n> ".length)
      keyClick(Qt.Key_Return)
      compare(ed.text, "> [!private]\n> one\n> \n> \n> two")
      compare(ed.rows[4].priv, true, "the block's last line is still private")
    }

    function test_leaving_a_callout_uses_the_blank_lines_there() {
      start("> [!private]\n> one\n> \n\nafter", "> [!private]\n> one\n> ".length)
      keyClick(Qt.Key_Return)
      compare(ed.text, "> [!private]\n> one\n\n\n\nafter", "a blank line on each side of the new one")
      compare(ed.cursorPosition, "> [!private]\n> one\n\n".length)
      start("> [!private]\n> one\n> \n\n\nafter", "> [!private]\n> one\n> ".length)
      keyClick(Qt.Key_Return)
      compare(ed.text, "> [!private]\n> one\n\n\n\nafter", "two there already: none added")
      start("> [!private]\n> one\n> \nafter", "> [!private]\n> one\n> ".length)
      keyClick(Qt.Key_Return)
      compare(ed.text, "> [!private]\n> one\n\n\n\nafter", "none there: two")
    }

    // Backspace at a line's start in a private block joins it to the line
    // above: taking its `> ` off split the block, and the lines below went
    // public. On the first line, the page is asked to unwrap the block.
    function test_backspace_in_a_callout_joins_never_splits() {
      start("> [!private]\n> one\n> two\n> three", "> [!private]\n> one\n> ".length)
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "> [!private]\n> onetwo\n> three")
      compare(ed.cursorPosition, "> [!private]\n> one".length)
      compare(ed.rows[2].priv, true)
      var asked = 0
      var conn = function () { asked++ }
      ed.privateUnwrap.connect(conn)
      ed.setCursor("> [!private]\n> ".length, true)
      keyClick(Qt.Key_Backspace)
      compare(asked, 1, "on the first line the block's mark goes, by the page")
      compare(ed.text, "> [!private]\n> onetwo\n> three", "…nothing written here")
      ed.privateUnwrap.disconnect(conn)
    }

    // Shift+Enter under a callout's title stays in the callout (2026-12-09):
    // a bare new line there was outside the private block, read by the agent.
    function test_shift_enter_under_a_callout_title_stays_in_it() {
      start("> [!private] Tonight")
      keyClick(Qt.Key_Return, Qt.ShiftModifier)
      compare(ed.text, "> [!private] Tonight\n> ")
      compare(ed.rows[1].priv, true)
      start("> [!private]\n> one")
      keyClick(Qt.Key_Return, Qt.ShiftModifier)
      compare(ed.text, "> [!private]\n> one\n> ", "a quoted line, as before")
    }

    // Delete at the end of the line above a private block (2026-12-09): it
    // took the block's mark off, and the block was private no more.
    function test_delete_above_a_private_block_keeps_its_mark() {
      stayed.clear()
      start("before\n> [!private]\n> mine", "before".length)
      keyClick(Qt.Key_Delete)
      compare(ed.text, "before\n> [!private]\n> mine", "words: nothing joins")
      compare(stayed.count, 1, "…and the page says why")
      start("before\n> [!private] Title\n> mine", "before".length)
      keyClick(Qt.Key_Delete)
      compare(ed.text, "before\n> [!private] Title\n> mine", "a titled mark too")
      start("before\n\n> [!private]\n> mine", "before\n".length)
      keyClick(Qt.Key_Delete)
      compare(ed.text, "before\n> [!private]\n> mine", "an empty line above goes itself")
      compare(ed.rows[2].priv, true)
      compare(ed.cursorPosition, "before\n> [!private]\n> ".length, "…the cursor at the block's first words")
      start("> [!private]\n> one\n> two", "> [!private]\n> one".length)
      keyClick(Qt.Key_Delete)
      compare(ed.text, "> [!private]\n> onetwo", "inside the block a line still joins")
    }

    function test_arrows_pass_over_the_private_mark() {
      start("before\n> [!private]\n> mine", 3)
      keyClick(Qt.Key_Down)
      compare(ed.focusedRow, 2, "down from the line above lands in the words")
      keyClick(Qt.Key_Up)
      compare(ed.focusedRow, 0, "and up goes back over it")
    }

    function test_rows_mark_the_papers_edges() {
      var r = Rows.derive("a\n\n> [!private]\n> one\n\nb")
      compare(r[1].paperBelow, true); compare(r[1].paperAbove, false)
      compare(r[3].paperEnd, true); compare(r[2].paperEnd, false)
      compare(r[4].paperAbove, true); compare(r[4].paperBelow, false)
    }

    function test_backspace_inside_a_quote_peels_a_layer_at_a_time() {
      start("> > - [ ] x", 6)          // before "x"
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "> > x", "the box first")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "> x", "then one quote")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "x", "then the other")
    }

    function test_tab_inside_a_callout_nests_inside_it() {
      start("> - a\n> - b")
      keyClick(Qt.Key_Tab)
      compare(JSON.stringify(ed.text), JSON.stringify("> - a\n> \t- b"))
      compare(ed.rows[1].level, 1)
      keyClick(Qt.Key_Backtab)              // what Shift+Tab arrives as
      compare(ed.text, "> - a\n> - b")
    }

    function test_a_box_inside_a_callout_ticks() {
      start("> - [ ] call mum")
      ed.toggleCheckbox(0)
      verify(/^> - \[x\] call mum ✅ \d{4}-\d{2}-\d{2}$/.test(ed.text), ed.text)
    }

    function test_enter_reports_finished_line() {
      var got = null
      var conn = function (i, t) { got = [i, t] }
      ed.returnFinished.connect(conn)
      start("\nwhat now?")
      keyClick(Qt.Key_Return)
      compare(got[0], 1); compare(got[1], "what now?")
      compare(ed.text, "\nwhat now?\n")
      ed.returnFinished.disconnect(conn)
    }

    function test_enter_mid_line_splits() {
      start("\n- [ ] alpha beta", 9)   // after "al"
      compare(focused().cursorPosition, 2)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- [ ] al\n- [ ] pha beta")
      compare(ed.focusedRow, 2)
      compare(focused().cursorPosition, 0)
    }

    // Enter before a line's first word makes room above it; the line stays
    // whole, its hidden mark with it, and the cursor stays on its words
    // (2026-11-11: a heading had left `## ` behind and gone down as plain
    // words; a ticked box had come back unticked).
    function enterAtWords(t, line) {
      ed.load(t)
      ed.setCursor(ed.rows[line].start + ed.rows[line].prefixLen, true)
      keyClick(Qt.Key_Return)
      type("A")
      return ed.text
    }
    function test_enter_before_the_words_makes_room_above() {
      compare(enterAtWords("\n## Title here\nx", 1), "\n\n## ATitle here\nx")
      compare(enterAtWords("\n- [x] done thing\nx", 1), "\n- [ ] \n- [x] Adone thing\nx")
      compare(enterAtWords("\n- [ ] due 📅 2026-11-12 ^d1\nx", 1), "\n- [ ] \n- [ ] Adue 📅 2026-11-12 ^d1\nx")
      compare(enterAtWords("\n3. third\n4. fourth", 1), "\n3. \n4. Athird\n5. fourth")
      compare(enterAtWords("\n\t- nested\nx", 1), "\n\t- \n\t- Anested\nx")
      compare(enterAtWords("\n> quoted\nx", 1), "\n> \n> Aquoted\nx")
      compare(enterAtWords("\n> # quoted heading\nx", 1), "\n> \n> # Aquoted heading\nx")
      compare(enterAtWords("\n> [!note] Title\n> body", 1), "\n\n> [!note] ATitle\n> body")
      compare(enterAtWords("\n  indented\nx", 1), "\n\n  Aindented\nx")
      compare(enterAtWords("\nplain\nx", 1), "\n\nAplain\nx")
      // At the end, Enter opens a line below as before.
      ed.load("\n## Title here")
      ed.setCursor(ed.text.length, true)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n## Title here\n")
      // One undo takes it back.
      ed.load("\n## Title")
      ed.setCursor(4, true)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n\n## Title")
      ed.undo()
      compare(ed.text, "\n## Title")
    }

    function test_two_enters_make_a_new_block() {
      start("\nfirst")
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_Return)
      type("second")
      compare(ed.text, "\nfirst\n\nsecond")
      compare(ed.rows[2].blank, true)
      compare(ed.rowItem(2).height, ed.rowItem(3).height)   // an empty line is as tall as a written one (2026-12-05)
    }

    // Enter on an empty nested item steps out a level, as Shift+Tab does;
    // only at the outermost level does it leave the list.
    function test_enter_on_an_empty_nested_item_steps_out_a_level() {
      var left = -1
      var conn = function (i) { left = i }
      ed.listLeft.connect(conn)
      start("\n- a\n\t- b\n\t\t- ")
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- a\n\t- b\n\t- ")
      compare(ed.focusedRow, 3)
      compare(left, -1)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- a\n\t- b\n- ")
      compare(left, -1)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- a\n\t- b\n")
      compare(left, 3)
      ed.listLeft.disconnect(conn)
    }

    function test_stepping_out_keeps_the_kind_and_the_writing_goes_on() {
      start("\n- [ ] a\n\t- [ ] ")
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- [ ] a\n- [ ] ")
      type("b")
      compare(ed.text, "\n- [ ] a\n- [ ] b")
      start("\n- a\n    - ")
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- a\n  - ")
    }

    function test_stepping_out_of_a_numbered_level_numbers_on() {
      start("\n1. a\n\t1. ")
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n1. a\n2. ")
    }

    // In the middle of a list, the list stays one block: no blank line.
    function test_stepping_out_mid_list_keeps_the_list_whole() {
      start("\n- a\n\t- \n- c", 8)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- a\n- \n- c")
      compare(ed.focusedRow, 2)
    }

    function test_stepping_out_is_one_undo() {
      start("\n- a\n\t- ")
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\n- a\n\t- ")
    }

    // Backspace: the kind first, then the indentation a level at a time.
    function test_backspace_takes_the_indent_a_level_at_a_time() {
      start("\n- a\n\t\t- b", 9)   // start of "b"
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n- a\n\t\tb")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n- a\n\tb")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n- a\nb")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n- ab")
    }

    function test_backspace_takes_kind_then_joins() {
      start("\npara\n- [ ] item", 9)   // start of "item"
      compare(focused().cursorPosition, 0)
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\npara\nitem")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\nparaitem")
      compare(ed.focusedRow, 1)
      compare(focused().cursorPosition, 4)
    }

    function test_delete_pulls_words_up() {
      start("\nfoo\n- [ ] bar", 4)
      keyClick(Qt.Key_Delete)
      compare(ed.text, "\nfoobar")
    }

    // Blank lines are places (2026-12-05): the arrows stop on each, so
    // they can be counted by walking over them.
    function test_arrows_stop_on_blank_lines() {
      start("\nabc\n\n\ndef", 2)
      keyClick(Qt.Key_Down)
      compare(ed.focusedRow, 2)
      keyClick(Qt.Key_Down)
      compare(ed.focusedRow, 3)
      keyClick(Qt.Key_Down)
      compare(ed.focusedRow, 4)
      keyClick(Qt.Key_Up)
      keyClick(Qt.Key_Up)
      keyClick(Qt.Key_Up)
      compare(ed.focusedRow, 1)
      keyClick(Qt.Key_Up)
      compare(ed.focusedRow, 0)   // the leading blank line too
      keyClick(Qt.Key_Down)
      keyClick(Qt.Key_End)
      keyClick(Qt.Key_Right)
      compare(ed.focusedRow, 2)
      compare(focused().cursorPosition, 0)
      keyClick(Qt.Key_Left)
      compare(ed.focusedRow, 1)
      compare(focused().cursorPosition, 3)
    }

    // A tick says the day it was done (✅, drawn quietly: the row's words
    // are still only the words), and an untick takes the day off again.
    function today() { return Qt.formatDate(new Date(), "yyyy-MM-dd") }

    function test_ctrl_l_ticks() {
      start("\n- [ ] read")
      var at = ed.cursorPosition
      keyClick(Qt.Key_L, Qt.ControlModifier)
      compare(ed.text, "\n- [x] read ✅ " + today())
      compare(ed.rows[1].checked, true)
      compare(ed.rows[1].body, "read")
      compare(ed.cursorPosition, at)
      keyClick(Qt.Key_L, Qt.ControlModifier)
      compare(ed.text, "\n- [ ] read")
      start("\nplain")
      keyClick(Qt.Key_L, Qt.ControlModifier)
      compare(ed.text, "\n- [ ] plain")
    }

    // A numbered item becomes a box too (2026-12-09).
    function test_ctrl_l_on_a_numbered_item() {
      start("\n1. a\n2. b\n3. c", "\n1. a\n2. b".length)
      keyClick(Qt.Key_L, Qt.ControlModifier)
      compare(ed.rows[2].kind, "task")
      compare(ed.rows[2].body, "b")
      compare(ed.text, "\n1. a\n- [ ] b\n3. c", "the other numbers stand")
      start("> 1. one", "> 1. one".length)
      keyClick(Qt.Key_L, Qt.ControlModifier)
      compare(ed.text, "> - [ ] one", "inside a quote, the quote stays")
    }

    function test_click_ticks() {
      start("\n- [ ] read\n\nother")
      ed.clickCheckbox(1)
      compare(ed.text, "\n- [x] read ✅ " + today() + "\n\nother")
      compare(ed.focusedRow, 1)
    }

    function test_tab_nests_items() {
      start("\n- one\n- two")
      keyClick(Qt.Key_Tab)
      compare(ed.text, "\n- one\n\t- two")
      compare(ed.rows[2].level, 1)
      compare(focused().text, "two")
      keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
      compare(ed.text, "\n- one\n- two")
    }

    function test_numbered_lists_nest() {
      // Tab under a number: a list of its own, starting at 1; the rest count on.
      start("\n1. one\n2. two\n3. three", 9)
      keyClick(Qt.Key_Tab)
      compare(ed.text, "\n1. one\n\t1. two\n2. three")
      compare(focused().text, "two")
      // Back out: it counts on from the item above.
      keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
      compare(ed.text, "\n1. one\n2. two\n3. three")
    }

    function test_nesting_takes_the_level_kind() {
      // A bullet moved out under "1." continues the count; one moved in
      // under bullets becomes a bullet.
      start("\n1. what problem\n\t- agentic AI\n\t- steer")
      keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
      compare(ed.text, "\n1. what problem\n\t- agentic AI\n2. steer")
      keyClick(Qt.Key_Tab)
      compare(ed.text, "\n1. what problem\n\t- agentic AI\n\t- steer")
      start("\n- [ ] task\n1. num", 13)
      keyClick(Qt.Key_Tab)
      compare(ed.text, "\n- [ ] task\n\t1. num")   // a checkbox lends no kind
    }

    function test_marker_typed_in_empty_item_replaces_it() {
      start("\n1. one\n\t1. ", 11)
      type("- ")
      compare(ed.text, "\n1. one\n\t- ")
      compare(ed.rows[2].kind, "bullet")
      type("sub")
      compare(ed.text, "\n1. one\n\t- sub")
      start("\n- ", 3)
      type("1. ")
      compare(ed.text, "\n1. ")
      start("\n1. ", 4)
      type("x - y")
      compare(ed.text, "\n1. x - y")   // only at the start of the words
    }

    // A marker typed at the start of an item's words takes the item's
    // place too: one list becomes the other without erasing anything.
    // Numbers typed this way count on from the item above. 2026-10-27.
    function test_marker_typed_before_the_words_replaces_it() {
      start("\n1. one\n2. two\n3. three", 11)   // start of "two"
      type("- ")
      compare(ed.text, "\n1. one\n- two\n3. three")
      compare(focused().text, "two")
      compare(focused().cursorPosition, 0)
      start("\n- a\n- b\n- c", 3)
      type("1. ")
      compare(ed.text, "\n1. a\n- b\n- c")
      ed.setCursor(8, true)   // start of "b"
      type("1. ")
      compare(ed.text, "\n1. a\n2. b\n- c")
      start("\n- [ ] call mum", 7)
      type("- ")
      compare(ed.text, "\n- call mum")
      start("\n- [ ] essay 📅 2026-10-30 ^d6", 7)
      type("- ")
      compare(ed.text, "\n- [ ] - essay 📅 2026-10-30 ^d6")   // a deadline is never dropped by typing
    }

    // Any kind typed at the start of a line's words takes the line's own
    // kind's place, not only a list's (2026-12-01): an H1 becomes an H2 by
    // typing `## `, with nothing taken off first.
    function test_any_kind_typed_before_the_words_replaces_it() {
      start("\n# Title\npara", 1)        // start of "Title"
      type("## ")
      compare(ed.text, "\n## Title\npara")
      compare(ed.rows[1].headingLevel, 2)
      compare(focused().text, "Title")
      compare(focused().cursorPosition, 0)
      type("# ")
      compare(ed.text, "\n# Title\npara")
      type("- ")
      compare(ed.text, "\n- Title\npara")
      type("# ")
      compare(ed.text, "\n# Title\npara")
      type("1. ")
      compare(ed.text, "\n1. Title\npara")
      type("### ")
      compare(ed.text, "\n### Title\npara")
      type("> ")
      compare(ed.text, "\n> Title\npara")
      start("\n## Plan", 1)
      type("- [ ] ")
      compare(ed.text, "\n- [ ] Plan")
      type("## ")
      compare(ed.text, "\n## Plan")
      type("> [!private] ")
      compare(ed.text, "\n> [!private] Plan")
      compare(ed.rows[1].kind, "calloutHead")
      // A heading cannot be indented: a nested item gives its indentation up.
      start("\n- a\n\t- b", 6)            // start of "b"
      type("## ")
      compare(ed.text, "\n- a\n## b")
      // What the line sits in stays: a heading in a quote stays in it.
      start("\n> # quoted", 3)
      type("## ")
      compare(ed.text, "\n> ## quoted")
      type("- ")
      compare(ed.text, "\n> - quoted")
      // Only a marker typed right at the start counts.
      start("\n# Title", 6)               // after "Tit"
      type("## ")
      compare(ed.text, "\n# Tit## le")
      start("\n# a")
      type(" ## b")
      compare(ed.text, "\n# a ## b")
      // A bound checkbox keeps its box.
      start("\n- [ ] essay 📅 2026-10-30 ^d6", 7)
      type("# ")
      compare(ed.text, "\n- [ ] # essay 📅 2026-10-30 ^d6")
    }

    // Enter inside a numbered list: the items below count on. 2026-10-27.
    function test_enter_in_a_numbered_list_numbers_on_below() {
      start("\n1. a\n2. b\n3. c", 5)   // end of "a"
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n1. a\n2. \n3. b\n4. c")
      compare(ed.focusedRow, 2)
      type("x")
      compare(ed.text, "\n1. a\n2. x\n3. b\n4. c")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\n1. a\n2. b\n3. c")   // the new item and its numbers, one step
      start("\n1. ab\n2. c", 5)   // between "a" and "b"
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n1. a\n2. b\n3. c")
      start("\n1. a\n\t1. x\n2. b", 5)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n1. a\n2. \n\t1. x\n3. b")
    }

    function test_a_date_lights_up_as_it_is_typed() {
      start("\n- [ ] essay")
      type(" by fr")
      verify(!ed.rowItem(1).pending, "not a date yet")
      type("i")
      verify(ed.rowItem(1).pending, "the date is lit up, its pill pending")
      compare(ed.rows[1].cueAt, "essay ".length)
      // The pill to be reads as the pill it becomes: "due Fri 4 Dec", "due tomorrow".
      verify(/^due (today|tomorrow|Fri \d)/.test(ed.rows[1].cueLabel), ed.rows[1].cueLabel)
      start("\n- [ ] call mum")
      type(" by phone")
      verify(!ed.rowItem(1).pending, "by phone is no date")
      start("\n- [ ] old line by friday")
      verify(!ed.rowItem(1).pending, "only the line being written lights up")
    }

    function test_backspace_right_away_keeps_the_date_as_words() {
      kept.clear()
      start("\n- [ ] essay by fr")
      type("i")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n- [ ] essay by fri", "nothing deleted")
      compare(kept.count, 1)
      compare(kept.signalArguments[0][0], "- [ ] essay by fri")
      // Later, Backspace is Backspace.
      kept.clear()
      start("\n- [ ] essay by fr")
      type("id")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n- [ ] essay by fri")
      compare(kept.count, 0)
    }

    function test_space_at_the_end_of_a_bound_lines_words() {
      var t = "\n- [ ] Initial paper 📅 2026-11-30 ^d9"
      start(t, 1 + "- [ ] Initial paper".length)
      type(" ")
      compare(focused().text, "Initial paper ", "the space stays with the words")
      type("v2")
      compare(ed.text, "\n- [ ] Initial paper v2 📅 2026-11-30 ^d9")
      compare(ed.rows[1].deadline, 9)
    }

    function test_undo_and_redo() {
      start("\nhello")
      type("!")
      keyClick(Qt.Key_Return)
      type("x")
      compare(ed.text, "\nhello!\nx")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\nhello!\n")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\nhello!")
      keyClick(Qt.Key_Z, Qt.ControlModifier | Qt.ShiftModifier)
      compare(ed.text, "\nhello!\n")
    }

    // The undo states are kept as what changed between them (2026-12-09),
    // the newest whole: undone, redone and rebased in any order, every
    // state is the very text and cursor a copy would have kept, and the
    // older ones hold far less than the note.
    function test_undo_states_kept_as_changes_are_the_states() {
      var seed = 5
      var rnd = function (n) { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n }
      var bits = ["a", "é", "📅", "\n", "- [ ] x", "\n\n", "words "]
      var text = "", stack = [], copies = []
      for (var i = 0; i < 400; i++) text += bits[rnd(bits.length)]
      for (var e = 0; e < 300; e++) {
        var how = rnd(5)
        if (how < 3) {
          copies.push({ text: text, cursor: rnd(text.length + 1) })
          stack = ed.pushState(stack, { text: copies[copies.length - 1].text, cursor: copies[copies.length - 1].cursor })
          var at = rnd(text.length + 1), cut = rnd(4)
          text = text.slice(0, at) + (how === 0 ? "" : bits[rnd(bits.length)]) + text.slice(Math.min(text.length, at + cut))
        } else if (how === 3 && stack.length > 0) {
          var top = stack[stack.length - 1]
          compare(top.text, copies[copies.length - 1].text, "the newest is whole")
          stack = ed.popState(stack)
          copies.pop()
          text = top.text                       // as undo gives it back
        } else {
          var was = text.split("\n")[rnd(text.split("\n").length)], now = was + "!"
          stack = ed.packedStates(ed.wholeStates(stack).map(function (s) { return { text: s.text.split("\n").map(function (l) { return l === was ? now : l }).join("\n"), cursor: s.cursor } }))
          copies = copies.map(function (s) { return { text: s.text.split("\n").map(function (l) { return l === was ? now : l }).join("\n"), cursor: s.cursor } })
          text = text.split("\n").map(function (l) { return l === was ? now : l }).join("\n")   // and the line itself (Page.catchUp)
        }
        var whole = ed.wholeStates(stack)
        compare(whole.length, copies.length)
        for (var k = 0; k < copies.length; k++) {
          compare(whole[k].text, copies[k].text, "state " + k + " after " + e)
          compare(whole[k].cursor, copies[k].cursor)
          if (k < copies.length - 1) verify(stack[k].text === undefined && stack[k].s.length < copies[k].text.length / 2, "kept as its change (state " + k + ")")
        }
      }
    }

    // A line the page catches up with the store (Page.catchUp) is written
    // into the saved states too: undoing the student's own edits around it
    // never takes it back, and redo keeps it as well.
    function test_rebase_is_never_undone() {
      var was = "- [ ] read 📅 2026-11-30 ^d9", now = "- [x] read 📅 2026-11-30 ^d9"
      start("\n" + was + "\nnotes")
      type("!")
      keyClick(Qt.Key_Return)
      type("x")
      ed.rebase(was, now)
      ed.replace(1, 1 + was.length, now)
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\n" + now + "\nnotes!\n")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\n" + now + "\nnotes!")
      keyClick(Qt.Key_Z, Qt.ControlModifier | Qt.ShiftModifier)
      compare(ed.text, "\n" + now + "\nnotes!\n")
      // A state where the line differs keeps its own: undoing to it is
      // the student's own words coming back, with the facts they had.
      ed.load("\n" + was + "\nnotes")
      ed.setCursor(1 + "- [ ] read".length, true)
      type("ing")
      var was2 = "- [ ] reading 📅 2026-11-30 ^d9", now2 = "- [x] reading 📅 2026-11-30 ^d9"
      ed.rebase(was2, now2)
      ed.replace(1, 1 + was2.length, now2)
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\n" + was + "\nnotes")
    }

    // Enter again and again on an empty line moves down each time, and
    // Backspace comes back a line at a time (2026-11-13): from the third,
    // nothing moved while empty lines piled up in the note.
    function test_each_empty_line_is_drawn() {
      start("hello\nnext", 5)
      var ys = []
      for (var i = 0; i < 4; i++) { keyClick(Qt.Key_Return); ys.push(ed.rowItem(ed.rows.length - 1).y) }
      compare(ed.text, "hello\n\n\n\n\nnext")
      for (var j = 1; j < ys.length; j++) verify(ys[j] > ys[j - 1], "Enter " + (j + 1) + " moved the next line down (" + ys + ")")
      keyClick(Qt.Key_Backspace)
      verify(ed.rowItem(ed.rows.length - 1).y < ys[3], "Backspace brings it back up")
    }

    function test_quote_continues_and_ends() {
      start("\n> [!private]")
      keyClick(Qt.Key_Return)
      type("mine")
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n> [!private]\n> mine\n\n")
      compare(ed.rows[2].priv, true)
    }

    function test_typed_callout_session() {
      start("\nq?\n")
      type("> [!private]")
      keyClick(Qt.Key_Return)
      type("secret")
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_Return)
      type("after")
      compare(ed.text, "\nq?\n> [!private]\n> secret\n\nafter")
    }

    function test_soft_break_stays_in_item() {
      start("\n- [ ] read")
      keyClick(Qt.Key_Return, Qt.ShiftModifier)
      type("notes")
      compare(ed.text, "\n- [ ] read\n  notes")
      compare(ed.rows[2].kind, "plain")
      compare(ed.rows[2].level, 1)
    }

    function test_programmatic_edit_keeps_cursor() {
      start("\n- [ ] a\nzzz")
      ed.remove(4, 5)
      ed.insert(4, "x")
      compare(ed.text, "\n- [x] a\nzzz")
      compare(ed.cursorPosition, ed.text.length)
      compare(focused().cursorPosition, 3)
    }

    function test_paste_splits_into_rows() {
      start("\n")
      focused().insert(0, "one\n# two")   // what a paste does to the field
      compare(ed.text, "\none\n# two")
      compare(ed.rows[2].kind, "heading")
      compare(ed.focusedRow, 2)
    }

    // Paste goes through the note's own plain clipboard, so a drawn row —
    // which is rich text, and would read what it is handed as html — takes
    // the same characters a plain one would.
    function test_paste_into_a_drawn_row() {
      start("\nread **chapter** seven", 1)
      compare(ed.rowItem(1).rich, true)
      ed.copyText("  a < b  ")
      ed.setCursor(ed.text.length, true)
      keyClick(Qt.Key_V, Qt.ControlModifier)
      compare(ed.text, "\nread **chapter** seven  a < b  ")
    }

    // Offsets across a drawn row are the body's, so a selection that crosses
    // it carries the markdown, not what is drawn.
    function test_a_selection_across_a_drawn_row_is_the_markdown() {
      start("\nread **chapter** seven\nnext line")
      ed.selectSpan(1, ed.text.length)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "read **chapter** seven\nnext line")
    }

    function test_cursor_rect_follows_new_line() {
      start("\nalpha\nbeta\n\ngamma")
      keyClick(Qt.Key_Return)
      var item = ed.rowItem(ed.focusedRow)
      compare(ed.focusedRow, 5)
      compare(ed.cursorRect.y, item.y + item.field.y + item.field.cursorRectangle.y)
      verify(ed.cursorRect.y > ed.rowItem(4).y)
    }

    function test_marks_map_to_bodies() {
      start("\n- [ ] read ch.7\nread more")
      var marks = [{ start: 7, end: 11 }, { start: 16, end: 20 }]   // the two "read"s
      var a = ed.marksIn(1, marks, 1, ed.rows)
      compare(a.length, 1); compare(a[0].a, 0); compare(a[0].b, 4); compare(a[0].kind, "match")
      var b = ed.marksIn(2, marks, 1, ed.rows)
      compare(b[0].a, 0); compare(b[0].kind, "current")
    }

    // Every row's marks found at once (marksByRow, 2026-12-09) are each
    // row's own (marksIn): marks across lines, in a line's marker, at its
    // ends, empty ones, the current one anywhere.
    function test_marks_found_at_once_are_each_rows_own() {
      var seed = 3
      var rnd = function (n) { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n }
      var kinds = ["# Title", "words here", "", "- [ ] a task 📅 2026-12-20", "> quote", "1. one", "  - nested"]
      for (var n = 0; n < 15; n++) {
        var lines = []
        for (var l = 0; l < 3 + rnd(15); l++) lines.push(kinds[rnd(kinds.length)])
        start(lines.join("\n"))
        var marks = [], at = 0
        while (at < ed.text.length && marks.length < 12) {
          at += rnd(20)
          marks.push({ start: at, end: at + rnd(12) })
          at = marks[marks.length - 1].end + 1
        }
        ed.currentMark = rnd(marks.length + 1) - 1
        ed.marks = marks
        for (var i = 0; i < ed.rows.length; i++)
          compare(JSON.stringify(ed.marksByRow[i] || []), JSON.stringify(ed.marksIn(i, marks, ed.currentMark, ed.rows)), "row " + i)
      }
      ed.marks = []
      ed.currentMark = -1
    }

    function test_select_lands_on_match() {
      start("\n- [ ] read ch.7\nnext", 1)
      ed.select(12, 14)   // "ch"
      compare(ed.focusedRow, 1)
      compare(focused().selectedText, "ch")
      compare(ed.cursorPosition, 14)
      type("X")
      compare(ed.text, "\n- [ ] read X.7\nnext")
    }

    function test_rect_at() {
      start("\nalpha\nbeta")
      var r = ed.rectAt(8)
      verify(r !== null)
      compare(r.y, ed.rowItem(2).y + ed.rowItem(2).field.y)
    }

    function test_shift_down_selects_across_lines() {
      start("\n- [ ] alpha\n- [ ] beta\ngamma", 9)   // after "al"
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      verify(ed.spanning)
      compare(ed.selStart, 9)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "pha\n- [ ] be")
      keyClick(Qt.Key_Right, Qt.ShiftModifier)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "pha\n- [ ] bet")
      type("X")
      compare(ed.text, "\n- [ ] alXa\ngamma")
      verify(!ed.spanning)
    }

    function test_selection_grows_from_a_line_selection() {
      start("\none two\nthree", 5)   // after "one "
      keyClick(Qt.Key_End, Qt.ShiftModifier)        // the field's own: "two"
      compare(focused().selectedText, "two")
      keyClick(Qt.Key_Down, Qt.ShiftModifier)       // carries on into "three"
      verify(ed.spanning)
      compare(ed.selAnchor, 5)
    }

    function test_backspace_and_escape_on_span() {
      start("\nabc\ndef\nghi", 2)
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_Escape)
      verify(!ed.spanning)
      compare(ed.text, "\nabc\ndef\nghi")
      ed.setCursor(2, true)
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\nahi")
      compare(ed.cursorPosition, 2)
    }

    function test_plain_arrow_collapses_span() {
      start("\nabc\ndef", 2)
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_Left)
      verify(!ed.spanning)
      compare(ed.cursorPosition, 2)
    }

    function test_tab_nests_every_selected_item() {
      start("\n- one\n- two\n- three", 3)
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_Tab)
      compare(ed.text, "\n\t- one\n\t- two\n\t- three")
      verify(ed.spanning)
      keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
      compare(ed.text, "\n- one\n- two\n- three")
    }

    // A letter an input method commits (a dead key's, a compose's, a
    // Korean or Japanese one, fcitx's) comes as text into the field, not
    // as a key: over lines selected it was put at the cursor and the lines
    // stayed (2026-12-09, the review). It takes their place, as a key's does.
    function test_a_committed_letter_over_lines_selected_replaces_them() {
      start("\nalpha\nbeta\nnext", 1)
      ed.selectSpan(ed.rows[1].start + 2, ed.rows[2].start + 2)
      verify(ed.spanning)
      var f = focused()
      f.insert(f.cursorPosition, "é")
      compare(ed.text, "\naléta\nnext")
      verify(!ed.spanning)
      compare(ed.cursorPosition, ed.rows[1].start + 3)
      compare(focused().text, "aléta")
      // The other way round: the cursor on the first line.
      start("\na **b** alpha\nbeta\nnext", 1)
      ed.selectSpan(ed.rows[2].start + 2, ed.rows[1].start + 10)
      f = focused()
      verify(ed.rowItem(1).rich)
      f.insert(f.cursorPosition, "한")
      compare(ed.text, "\na **b** al한ta\nnext")
      compare(ed.rowItem(1).plain(), ed.rows[1].body, "and the line shows it")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\na **b** alpha\nbeta\nnext")
    }

    function test_cut_and_paste_carry_markdown() {
      start("\n- [ ] alpha\n# head\ntail", 7)
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_End, Qt.ShiftModifier)
      keyClick(Qt.Key_X, Qt.ControlModifier)
      compare(ed.text, "\n- [ ] \ntail")
      keyClick(Qt.Key_End, Qt.ControlModifier)
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_V, Qt.ControlModifier)
      compare(ed.text, "\n- [ ] \ntail\nalpha\n# head")
      compare(ed.rows[4].kind, "heading")
    }

    function test_ctrl_a_selects_everything() {
      start("\none\ntwo", 2)
      keyClick(Qt.Key_A, Qt.ControlModifier)
      keyClick(Qt.Key_A, Qt.ControlModifier)
      keyClick(Qt.Key_A, Qt.ControlModifier)             // line, block, then everything
      compare(ed.selStart, 0); compare(ed.selEnd, ed.text.length)
    }

    function test_mouse_drag_selects_across_lines() {
      start("\nalpha\nbeta\ngamma", 1)
      var a = ed.rowItem(1), c = ed.rowItem(3)
      mousePress(ed, a.field.x + 2, a.y + a.height / 2)
      mouseMove(ed, c.field.x + c.field.width - 2, c.y + c.height / 2)
      mouseRelease(ed, c.field.x + c.field.width - 2, c.y + c.height / 2)
      verify(ed.spanning)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "alpha\nbeta\ngamma")
    }

    // Where column `col` of row i is drawn, in editor coordinates.
    function spot(i, col) {
      var it = ed.rowItem(i), f = it.field
      var r = f.positionToRectangle(col)
      return { x: f.x + r.x + 1, y: it.y + f.y + r.y + r.height / 2 }
    }
    function picked() {
      if (ed.spanning) return ed.text.slice(ed.selStart, ed.selEnd)
      var it = ed.rowItem(ed.focusedRow)
      return it ? it.field.selectedText : ""
    }

    // A paragraph that wraps onto three lines, selected whole: its middle
    // line is painted too, not only the first and the last.
    function test_a_wrapped_selection_paints_every_line() {
      var long = "a long paragraph that wraps across several lines on the page, the way prose does when a thought is written down by hand and goes on for longer than one line"
      start("\nshort\n" + long + "\nafter", 1)
      var f = ed.rowItem(2).field
      var lineH = f.positionToRectangle(0).height
      verify(f.contentHeight > lineH * 2.5, "the paragraph wraps onto three lines or more")
      mousePress(ed, spot(1, 0).x, spot(1, 0).y)
      mouseMove(ed, spot(3, 3).x, spot(3, 3).y)
      mouseRelease(ed, spot(3, 3).x, spot(3, 3).y)
      compare(picked(), "short\n" + long + "\naft")
      var it = ed.rowItem(2)
      var img = grabImage(ed)
      // The middle line's right edge, past where its words stop.
      verify(Qt.colorEqual(img.pixel(f.x + f.width - 1, it.y + f.y + lineH * 1.5), ed.selectionColor),
             "the middle line is painted")
    }

    // A drag passing over blank lines never moves the lines below: a blank
    // line opens to a full line only for a cursor, not for a selection.
    function test_a_drag_over_blank_lines_holds_the_page_still() {
      start("\nalpha one\n\nbeta two\n\n\ngamma three", 1)
      var x = spot(1, 3).x, y0 = spot(1, 3).y, y1 = spot(6, 3).y
      var gammaY = ed.rowItem(6).y
      mousePress(ed, x, y0)
      for (var y = y0; y <= y1; y++) {
        mouseMove(ed, x, y)
        compare(ed.rowItem(6).y, gammaY, "still at y " + y)
      }
      mouseRelease(ed, x, y1)
      compare(picked(), "ha one\n\nbeta two\n\n\ngam")
      compare(ed.rowItem(6).y, gammaY)
    }

    // A click on a blank line puts the cursor there, and nothing moves.
    function test_a_click_on_a_blank_line_puts_the_cursor_there() {
      start("\nalpha\n\nbeta", 1)
      var it = ed.rowItem(2)
      var h = it.height, betaY = ed.rowItem(3).y
      mouseClick(ed, 20, it.y + it.height / 2)
      compare(ed.focusedRow, 2)
      compare(ed.rowItem(2).height, h, "already a line's height")
      compare(ed.rowItem(3).y, betaY)
    }

    function test_triple_click_selects_the_line() {
      start("\n- [ ] one two three\nfour five six", 1)
      var p = spot(1, 5)
      mouseDoubleClickSequence(ed, p.x, p.y)
      compare(picked(), "two")
      mouseClick(ed, p.x, p.y)
      compare(picked(), "one two three")
      keyClick("X")
      compare(ed.text, "\n- [ ] X\nfour five six")
    }

    // Held after a double-click, the selection grows a word at a time,
    // keeping the first word whichever way it goes.
    function test_double_click_drag_grows_by_words() {
      start("\none two three\nfour five six", 1)
      var p = spot(1, 5)
      // Pressed twice, quickly: the second press is a double-click, held.
      mousePress(ed, p.x, p.y); mouseRelease(ed, p.x, p.y, Qt.LeftButton, Qt.NoModifier, 1)
      mousePress(ed, p.x, p.y, Qt.LeftButton, Qt.NoModifier, 1)
      compare(picked(), "two")
      mouseMove(ed, spot(2, 6).x, spot(2, 6).y)
      compare(picked(), "two three\nfour five")
      mouseMove(ed, spot(1, 1).x, spot(1, 1).y)
      compare(picked(), "one two")
      mouseMove(ed, p.x + 3, p.y)
      compare(picked(), "two")
      mouseRelease(ed, p.x + 3, p.y)
    }

    function test_triple_click_drag_grows_by_lines() {
      start("\nalpha one\nbeta two\ngamma three", 1)
      var p = spot(2, 2)
      mouseDoubleClickSequence(ed, p.x, p.y)
      mousePress(ed, p.x, p.y)
      compare(picked(), "beta two")
      mouseMove(ed, spot(3, 1).x, spot(3, 1).y)
      compare(picked(), "beta two\ngamma three")
      mouseMove(ed, spot(1, 4).x, spot(1, 4).y)
      compare(picked(), "alpha one\nbeta two")
      mouseRelease(ed, spot(1, 4).x, spot(1, 4).y)
    }

    function test_shift_click_carries_on_from_a_double_clicked_word() {
      start("\none two three\nfour five six", 1)
      mouseDoubleClickSequence(ed, spot(1, 5).x, spot(1, 5).y)
      mouseClick(ed, spot(2, 9).x, spot(2, 9).y, Qt.LeftButton, Qt.ShiftModifier)
      compare(picked(), "two three\nfour five")
    }

    function test_click_still_ticks_through_pointer() {
      start("\n- [ ] read\nother")
      var r = ed.rowItem(1)
      mouseClick(ed, r.box.x + r.box.width / 2, r.y + r.box.y + r.box.height / 2)
      compare(ed.text, "\n- [x] read ✅ " + today() + "\nother")
    }

    function test_bound_tail_is_lifted() {
      var r = Rows.derive("- [ ] chapter 2 draft #thesis 📅 2026-10-16 17:00 ^d6")
      compare(r[0].body, "chapter 2 draft #thesis")
      compare(r[0].deadline, 6)
      // Open, it says what the dashboard says; closed, when it was due.
      compare(r[0].dueLabel, Say.sayDue("2026-10-16 17:00", new Date()))
      compare(Rows.derive("- [x] chapter 2 draft 📅 2026-10-16 17:00 ✅ 2026-10-15 ^d6")[0].dueLabel.indexOf("16 Oct · 17:00") >= 0, true)
      var soon = new Date(); soon.setDate(soon.getDate() + 1)
      compare(Rows.derive("- [ ] soon 📅 " + Qt.formatDate(soon, "yyyy-MM-dd") + " ^d7")[0].dueLabel, "due tomorrow")
      var gone = new Date(); gone.setDate(gone.getDate() - 3)
      compare(Rows.derive("- [ ] slipped 📅 " + Qt.formatDate(gone, "yyyy-MM-dd") + " ^d8")[0].dueLabel, "3 days late")
      var u = Rows.derive("- [ ] old 📅 2026-10-16")[0]
      compare(u.body, "old"); compare(u.deadline, 0); verify(u.dueLabel !== "")
      compare(Rows.derive("- [ ] typing ")[0].body, "typing ")   // trailing space stays
      compare(Rows.derive("plain 📅 2026-10-16")[0].body, "plain 📅 2026-10-16")
    }

    function test_priority_and_do_date_are_lifted() {
      // A do-date accepted from the planner, and a priority: drawn in the
      // pill, never in the words; the line on disk stays as it is.
      var raw = "- [ ] roles planned ⏫ ⏳ " + today() + " 📅 2099-10-30 ^d7"
      var r = Rows.derive(raw)[0]
      compare(r.body, "roles planned")
      compare(r.deadline, 7)
      compare(r.dueLabel.indexOf("▲ do today · ") === 0, true, r.dueLabel)
      compare(r.raw, raw)
      var only = Rows.derive("- [ ] read ch. 4 ⏳ 2099-01-05")[0]
      compare(only.body, "read ch. 4"); compare(only.deadline, 0); compare(only.dueAt, 0)
      compare(only.dueLabel.indexOf("do ") === 0, true, only.dueLabel)
      // Past do-dates still show while the task is open; ticked tasks drop them.
      compare(Rows.derive("- [ ] old ⏳ 2001-01-05")[0].dueLabel, "do Fri 5 Jan 2001")
      var yest = new Date(); yest.setDate(yest.getDate() - 1)
      var yestIso = Qt.formatDate(yest, "yyyy-MM-dd")
      compare(Rows.derive("- [ ] slipped ⏳ " + yestIso)[0].dueLabel, "do yesterday")
      compare(Rows.derive("- [x] done ⏳ 2099-01-05 ✅ 2026-11-01")[0].dueLabel, "")
      // Out of the Tasks order (a priority after the do-date): only what
      // ends the line is lifted, the rest stays words.
      compare(Rows.derive("- [ ] odd ⏳ 2099-01-05 ⏫")[0].body, "odd ⏳ 2099-01-05")
    }

    function test_typing_keeps_the_tail() {
      start("\n- [ ] draft 📅 2026-10-16 ^d6", 12)   // end of "draft"
      compare(focused().text, "draft")
      type("s")
      compare(ed.text, "\n- [ ] drafts 📅 2026-10-16 ^d6")
    }

    function test_enter_at_end_of_bound_line_starts_after_tail() {
      start("\n- [ ] draft 📅 2026-10-16 ^d6", 12)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n- [ ] draft 📅 2026-10-16 ^d6\n- [ ] ")
    }

    function test_backspace_on_bound_box_drops_the_tail() {
      start("\n- [ ] draft 📅 2026-10-16 ^d6", 7)   // start of "draft"
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\ndraft")
    }

    function test_joins_keep_the_tail_at_the_end() {
      start("\n- [ ] draft 📅 2026-10-16 ^d6\nmore", 12)
      keyClick(Qt.Key_Delete)
      compare(ed.text, "\n- [ ] draftmore 📅 2026-10-16 ^d6")
      start("\n- [ ] draft 📅 2026-10-16 ^d6\nmore", 31)   // start of "more" (📅 is two UTF-16 units)
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n- [ ] draftmore 📅 2026-10-16 ^d6")
      compare(ed.cursorPosition, 12)
    }

    function test_word_steps() {
      compare(Rows.wordStep("one two  three", 0, 1), 4)
      compare(Rows.wordStep("one two  three", 5, 1), 9)
      compare(Rows.wordStep("one two  three", 9, -1), 4)
      // A Mac's Opt+→: to the end of the word.
      compare(Rows.wordStep("one two  three", 0, 1, true), 3)
      compare(Rows.wordStep("one two  three", 3, 1, true), 7)
      compare(Rows.wordStep("one two  three", 7, 1, true), 14)
      compare(Rows.wordStep("one two", 7, -1), 4)
      compare(Rows.wordStep("ação e año", 0, 1), 5)        // accents stay inside a word
      compare(Rows.wordStep("end.", 0, 1), 4)
    }

    function test_ctrl_shift_right_selects_a_word() {
      start("\nalpha beta gamma\nnext line", 1)
      keyClick(Qt.Key_Right, wordMod | Qt.ShiftModifier)
      verify(!ed.spanning)
      compare(focused().selectedText.trim(), "alpha")
      keyClick(Qt.Key_Right, wordMod | Qt.ShiftModifier)
      compare(focused().selectedText.trim(), "alpha beta")
    }

    function test_ctrl_shift_left_selects_a_word_back() {
      start("\nalpha beta gamma", 17)   // end of the line
      keyClick(Qt.Key_Left, wordMod | Qt.ShiftModifier)
      compare(focused().selectedText, "gamma")
    }

    function test_ctrl_shift_right_carries_on_by_word_across_lines() {
      start("\nalpha\nnext line", 6)   // end of "alpha"
      keyClick(Qt.Key_Right, wordMod | Qt.ShiftModifier)   // the line break
      verify(ed.spanning)
      keyClick(Qt.Key_Right, wordMod | Qt.ShiftModifier)   // "next " (a Mac's Opt: "next", to the word's end)
      compare(ed.text.slice(ed.selStart, ed.selEnd), mac ? "\nnext" : "\nnext ")
    }

    function test_ctrl_right_at_line_end_goes_on() {
      start("\nalpha\nnext", 6)
      keyClick(Qt.Key_Right, wordMod)
      compare(ed.focusedRow, 2)
      compare(focused().cursorPosition, 0)
    }

    // On a Mac the note answers to the Mac's own text keys (2026-11-28).
    function test_mac_text_keys() {
      if (!mac) skip("macOS's own text keys: run on macOS")
      start("\none two three\nnext", 5)                     // after "one"
      keyClick(Qt.Key_Right, Qt.ControlModifier)            // Cmd+→: the line's end
      compare(Rows.columnIn(ed.rows[1], ed.cursorPosition), "one two three".length)
      keyClick(Qt.Key_Left, Qt.ControlModifier)             // Cmd+←: its start
      compare(Rows.columnIn(ed.rows[1], ed.cursorPosition), 0)
      keyClick(Qt.Key_Right, Qt.AltModifier)                // Opt+→: a word
      compare(Rows.columnIn(ed.rows[1], ed.cursorPosition), 3)
      keyClick(Qt.Key_Right, Qt.AltModifier | Qt.ShiftModifier)   // Opt+Shift+→: a word more, selected
      compare(focused().selectedText, " two")
      keyClick(Qt.Key_Right, Qt.ControlModifier | Qt.ShiftModifier) // Cmd+Shift+→: on to the line's end
      compare(focused().selectedText, " two three")
      ed.setCursor(ed.rows[1].start + 7, true)
      keyClick(Qt.Key_Backspace, Qt.AltModifier)            // Opt+⌫: the word before
      compare(ed.text, "\none  three\nnext")
      start("\nalpha\nnext", 2)
      keyClick(Qt.Key_Down, Qt.ControlModifier | Qt.ShiftModifier)  // Cmd+Shift+↓: selected to the note's end
      verify(ed.spanning)
      compare(ed.selEnd, ed.text.length)
      // Cmd+⌫ takes the line before the cursor, Cmd+Del the line after it
      // (2026-11-29), as every Mac text does.
      start("\none two three\nnext", 2)
      ed.setCursor(ed.rows[1].start + 7, true)
      keyClick(Qt.Key_Backspace, Qt.ControlModifier)
      compare(ed.text, "\n three\nnext")
      ed.setCursor(ed.rows[1].start + 1, true)
      keyClick(Qt.Key_Delete, Qt.ControlModifier)
      compare(ed.text, "\n \nnext")
      // Option types on a Mac: over lines selected, what it types is put
      // in their place, as a plain letter is.
      start("\nalpha\nbeta\nnext", 2)
      ed.setCursor(ed.rows[1].start + 2, true)
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      verify(ed.spanning)
      keyClick("#", Qt.AltModifier)
      compare(ed.text, "\nal#ta\nnext")
      // The Control key's letters, Cocoa's (Qt's Meta on a Mac): ⌃N and ⌃P
      // go from line to line of the note, which are fields of their own;
      // ⌃E and ⌃A the line's ends; ⌃K the rest of the line, ⌃H a character.
      start("\nalpha\nbeta\nnext", 2)
      keyClick(Qt.Key_N, Qt.MetaModifier)
      compare(ed.focusedRow, 2)
      keyClick(Qt.Key_P, Qt.MetaModifier)
      compare(ed.focusedRow, 1)
      keyClick(Qt.Key_E, Qt.MetaModifier)
      compare(Rows.columnIn(ed.rows[1], ed.cursorPosition), "alpha".length)
      keyClick(Qt.Key_A, Qt.MetaModifier)
      compare(Rows.columnIn(ed.rows[1], ed.cursorPosition), 0)
      ed.setCursor(ed.rows[1].start + 2, true)
      keyClick(Qt.Key_K, Qt.MetaModifier)
      compare(ed.text, "\nal\nbeta\nnext")
      keyClick(Qt.Key_H, Qt.MetaModifier)
      compare(ed.text, "\na\nbeta\nnext")
      keyClick(Qt.Key_B, Qt.MetaModifier)
      compare(Rows.columnIn(ed.rows[1], ed.cursorPosition), 0)
      keyClick(Qt.Key_F, Qt.MetaModifier)
      compare(Rows.columnIn(ed.rows[1], ed.cursorPosition), 1)
      keyClick(Qt.Key_B, Qt.MetaModifier)
      keyClick(Qt.Key_D, Qt.MetaModifier)
      compare(ed.text, "\n\nbeta\nnext")
    }

    function test_ctrl_shift_end_still_reaches_the_note_end() {
      start("\nalpha\nnext", 2)
      keyClick(Qt.Key_End, Qt.ControlModifier | Qt.ShiftModifier)
      verify(ed.spanning)
      compare(ed.selEnd, ed.text.length)
    }

    function test_ctrl_shift_up_selects_to_block_start() {
      // One paragraph of three lines, then a blank, then another block.
      start("\nfirst line\nsecond line\nthird line\n\nnext block", 20)   // "second l|ine"
      keyClick(Qt.Key_Up, blockMod | Qt.ShiftModifier)
      verify(ed.spanning)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "first line\nsecond l")
    }

    function test_ctrl_shift_down_selects_to_block_end() {
      start("\nfirst line\nsecond line\nthird line\n\nnext block", 18)   // after "first l" + "ine\ns"
      keyClick(Qt.Key_Down, blockMod | Qt.ShiftModifier)
      compare(ed.text.slice(ed.selStart, ed.selEnd), ed.text.slice(18, ed.text.indexOf("\n\nnext")))
    }

    function test_ctrl_shift_again_takes_the_next_block() {
      start("\nfirst block\n\nsecond block\nstill second\n\nthird", 2)
      keyClick(Qt.Key_Down, blockMod | Qt.ShiftModifier)   // to the end of "first block"
      compare(ed.selEnd, ed.text.indexOf("\n\nsecond"))
      keyClick(Qt.Key_Down, blockMod | Qt.ShiftModifier)   // on through the second block
      compare(ed.selStart, 2)
      compare(ed.selEnd, ed.text.indexOf("\n\nthird"))
      // Up takes the top edge up, to its block's start; the bottom stays
      // (2026-11-11: it had moved the cursor's end, shrinking it).
      keyClick(Qt.Key_Up, blockMod | Qt.ShiftModifier)
      compare(ed.selStart, 1)
      compare(ed.selEnd, ed.text.indexOf("\n\nthird"))
    }

    function test_ctrl_shift_up_on_a_list_item_stops_at_its_text() {
      start("\n- [ ] read ch.7 carefully", 17)   // "read ch.7 |carefully"
      keyClick(Qt.Key_Up, blockMod | Qt.ShiftModifier)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "read ch.7 ")   // the box is not part of the words
    }

    function test_alt_up_down_move_the_line() {
      start("\none\n- [ ] two\nthree", 12)             // "t|wo"
      keyClick(Qt.Key_Up, Qt.AltModifier)
      compare(ed.text, "\n- [ ] two\none\nthree")
      compare(ed.cursorPosition, 8)                        // still "t|wo"
      keyClick(Qt.Key_Down, Qt.AltModifier)
      keyClick(Qt.Key_Down, Qt.AltModifier)
      compare(ed.text, "\none\nthree\n- [ ] two")
      keyClick(Qt.Key_Down, Qt.AltModifier)                // the last line stays last
      compare(ed.text, "\none\nthree\n- [ ] two")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\none\n- [ ] two\nthree")       // each move is one undo
    }

    function test_alt_up_moves_every_line_selected() {
      start("\na\nb\nc\nd", 3)                          // in "b"
      ed.selectSpan(3, 6)                                  // "b" through "c"
      keyClick(Qt.Key_Up, Qt.AltModifier)
      compare(ed.text, "\nb\nc\na\nd")
      compare(ed.text.slice(ed.selStart, ed.selEnd), "b\nc")
    }

    function test_ctrl_a_climbs_line_block_note() {
      var t = "\nfirst one\nfirst two\n\n- [ ] solo\n\nlast"
      start(t, t.indexOf("irst two"))
      keyClick(Qt.Key_A, Qt.ControlModifier)
      compare(picked(), "first two")
      keyClick(Qt.Key_A, Qt.ControlModifier)
      compare(picked(), "first one\nfirst two")
      keyClick(Qt.Key_A, Qt.ControlModifier)
      compare(picked(), t)
      keyClick(Qt.Key_A, Qt.ControlModifier)
      compare(picked(), t)
    }

    // Ctrl+A climbs through lists and sections (2026-11-11): a bullet had
    // gone from its line to the whole note in one press.
    readonly property string ladderDay: "# Day\nintro words\n\n## Seminar\nfirst para\nstill para\n\n- one\n- two\n  - two.a\n  - two.b\n- three\n\nlast para\n## Other\nx"
    function climb(needle, n) {
      start(ladderDay, ladderDay.indexOf(needle) + 1)
      var out = []
      for (var k = 0; k < n; k++) {
        keyClick(Qt.Key_A, Qt.ControlModifier)
        out.push(ed.spanning ? ed.text.slice(ed.selStart, ed.selEnd) : focused().selectedText)
      }
      return out
    }
    function test_ctrl_a_climbs_a_list_then_its_section() {
      var list = "- one\n- two\n  - two.a\n  - two.b\n- three"
      var seminar = "## Seminar\nfirst para\nstill para\n\n" + list + "\n\nlast para"
      compare(climb("one", 4), ["one", list, seminar, ladderDay])
      compare(climb("two.a", 5), ["two.a", "- two\n  - two.a\n  - two.b", list, seminar, ladderDay])
      compare(climb("still", 4), ["still para", "first para\nstill para", seminar, ladderDay])
      // On a heading: its words, then its section.
      compare(climb("Seminar", 2), ["Seminar", seminar])
    }

    // With a block selected, Ctrl+Shift+Up / Down grow it a block at a time
    // at that edge, whichever end the cursor is at; Shift+arrows still take
    // some back from the cursor's end.
    function test_ctrl_shift_arrows_grow_a_selected_block() {
      start(ladderDay, ladderDay.indexOf("still"))
      keyClick(Qt.Key_A, Qt.ControlModifier)
      keyClick(Qt.Key_A, Qt.ControlModifier)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "first para\nstill para")
      keyClick(Qt.Key_Down, blockMod | Qt.ShiftModifier)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "first para\nstill para\n\n- one")
      keyClick(Qt.Key_Up, blockMod | Qt.ShiftModifier)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "## Seminar\nfirst para\nstill para\n\n- one")   // the heading whole
      keyClick(Qt.Key_Up, blockMod | Qt.ShiftModifier)
      compare(ed.text.slice(ed.selStart, ed.selEnd), "intro words\n\n## Seminar\nfirst para\nstill para\n\n- one")
      var top = ed.selStart, bottom = ed.selEnd
      keyClick(Qt.Key_Down, Qt.ShiftModifier)                          // the cursor's end is the top one now
      verify(ed.selStart > top)
      compare(ed.selEnd, bottom)
      // Esc after a Ctrl+A climb puts the cursor back where it was.
      keyClick(Qt.Key_Escape)
      verify(!ed.spanning)
      compare(ed.cursorPosition, ladderDay.indexOf("still"))
    }

    function test_ctrl_a_passes_a_step_that_changes_nothing() {
      var t = "\nfirst\n\n- [ ] solo\n\nlast"
      start(t, t.indexOf("olo"))
      keyClick(Qt.Key_A, Qt.ControlModifier)
      compare(picked(), "solo")
      keyClick(Qt.Key_A, Qt.ControlModifier)          // the block is the line: on to the note
      compare(picked(), t)
      start(t, t.indexOf("\n\n- ") + 1)               // a blank line holds nothing of its own
      keyClick(Qt.Key_A, Qt.ControlModifier)
      compare(picked(), t)
    }

    function test_ctrl_a_climbs_from_a_selection_made_by_hand() {
      var t = "\nfirst one\nfirst two\n\nlast"
      start(t, t.indexOf("first two"))
      for (var i = 0; i < 5; i++) keyClick(Qt.Key_Right, Qt.ShiftModifier)
      compare(picked(), "first")
      keyClick(Qt.Key_A, Qt.ControlModifier)
      compare(picked(), "first two")
      ed.selectSpan(t.indexOf("first two"), t.length - 1)   // across the blank line: the block is not enough
      keyClick(Qt.Key_A, Qt.ControlModifier)
      compare(picked(), t)
    }

    function test_ctrl_a_then_typing_replaces_what_the_step_took() {
      var t = "\nfirst one\nfirst two\n\nlast"
      start(t, t.indexOf("irst two"))
      keyClick(Qt.Key_A, Qt.ControlModifier)
      keyClick(Qt.Key_A, Qt.ControlModifier)
      type("x")
      compare(ed.text, "\nx\n\nlast")
    }

    function test_escape_lets_go_and_the_cursor_comes_back() {
      var t = "\nfirst one\nfirst two\n\nlast"
      var at = t.indexOf("irst two")
      start(t, at)
      keyClick(Qt.Key_A, Qt.ControlModifier)
      keyClick(Qt.Key_A, Qt.ControlModifier)
      keyClick(Qt.Key_A, Qt.ControlModifier)
      keyClick(Qt.Key_Escape)
      verify(!ed.spanning)
      compare(ed.cursorPosition, at)
      compare(ed.text, t)
      // by hand, the cursor stays at the end that moved
      start(t, t.indexOf("first one"))
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_Escape)
      verify(!ed.spanning)
      compare(ed.cursorPosition, t.indexOf("first two"))
    }

    function test_escape_on_words_picked_in_a_line_only_lets_go() {
      var filtered = []
      ed.keyFilter = function (e) { if (e.key === Qt.Key_Escape) filtered.push(e.key); return e.key === Qt.Key_Escape }
      start("\nfirst one", 1)
      for (var i = 0; i < 5; i++) keyClick(Qt.Key_Right, Qt.ShiftModifier)
      var seen = picked()
      keyClick(Qt.Key_Escape)
      var after = picked(), asked = filtered.length
      keyClick(Qt.Key_Escape)
      var next = filtered.length
      ed.keyFilter = null
      compare(seen, "first")
      compare(after, "")
      compare(asked, 0)                                  // the page was not asked
      compare(next, 1)                                   // the next one is the page's
    }

    function test_block_rect() {
      start("\nalpha\nbeta\n\ngamma")
      var r = ed.blockRect(1, 3)
      verify(r !== null)
      compare(r.y, ed.rowItem(1).y)
      compare(r.h, ed.rowItem(2).y + ed.rowItem(2).height - ed.rowItem(1).y)
    }

    // One project's part of the day (Focus.js, 2026-11-11): only the lines
    // its tag claims are drawn, and nothing typed reaches a folded one.
    readonly property string day: "Morning notes.\n\n# Design Studio #studio\nthe crit\n- [ ] sketch\n\n# Thesis #thesis\n- [ ] ask Chris #studio\n- [ ] read ch.2\n# Team #studio\nnotes"
    function row() { return Rows.rowAt(ed.rows, ed.cursorPosition) }
    function lineEnd(i) { return ed.rows[i].bodyEnd }

    function test_focus_draws_only_the_project() {
      start(day); ed.setCursor(lineEnd(3), true)
      ed.focusTag = "studio"
      verify(!ed.rowItem(0).visible); compare(ed.rowItem(0).height, 0)
      verify(ed.rowItem(2).visible); verify(ed.rowItem(3).visible)
      verify(!ed.rowItem(6).visible); verify(ed.rowItem(7).visible); verify(!ed.rowItem(8).visible)
      compare(ed.foldAbove[2], 1); compare(ed.foldAbove[7], 1); compare(ed.foldAbove[9], 1)
      verify(ed.rowItem(2).foldTop > 0)
      compare(ed.blockRect(0, 1), null)          // nothing to mark where nothing is drawn
      ed.focusTag = ""
      verify(ed.rowItem(0).visible); compare(ed.shown, null)
    }

    function test_focus_keys_pass_over_the_folds() {
      start(day); ed.setCursor(lineEnd(4), true)
      ed.focusTag = "studio"
      ed.setCursor(lineEnd(4), true)
      keyClick(Qt.Key_Down)
      compare(row(), 7)                           // past the blank and the thesis heading
      keyClick(Qt.Key_Down)
      compare(row(), 9)
      keyClick(Qt.Key_Up)
      compare(row(), 7)
      keyClick(Qt.Key_Home)
      keyClick(Qt.Key_Left)
      compare(row(), 4)
      // Backspace at a run's first line never joins it to a folded one.
      ed.setCursor(ed.rows[7].start + ed.rows[7].prefixLen, true)
      keyClick(Qt.Key_Backspace)                  // takes the box off, as anywhere
      keyClick(Qt.Key_Backspace)
      compare(ed.text.split("\n")[6], "# Thesis #thesis")
      compare(ed.focusTag, "studio")
    }

    function test_focus_keeps_what_is_typed_in_view() {
      start(day); ed.setCursor(lineEnd(4), true)
      ed.focusTag = "studio"
      ed.setCursor(lineEnd(4), true)
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_Return)                     // an empty item ends the list
      type("# New idea")
      var i = row()
      compare(ed.rows[i].raw, "# New idea")
      verify(ed.isShown(i), "a heading typed in the view stays in it")
      verify(ed.rowItem(i).visible)
      compare(ed.focusTag, "studio")
    }

    // Enter at the end of a section with a blank line after it, or on a
    // tagged heading with nothing under it yet (2026-11-29): the new empty
    // line, beside the blank one already there, read as added below that
    // one, between two folded lines; it stayed folded, and the cursor on it
    // gave the whole day back.
    function test_focus_keeps_a_line_made_beside_a_blank_one() {
      var t = "Morning notes.\n\n# Studio #studio\nthe crit\n\n# Thesis #thesis\nch.2"
      start(t); ed.focusTag = "studio"
      ed.setCursor(lineEnd(3), true)              // "the crit"
      keyClick(Qt.Key_Return)
      compare(ed.focusTag, "studio", "the view stays")
      compare(row(), 4)
      verify(ed.isShown(4), "the new line is drawn")
      type("more")
      compare(ed.text, "Morning notes.\n\n# Studio #studio\nthe crit\nmore\n\n# Thesis #thesis\nch.2")
      compare(ed.focusTag, "studio")

      t = "Morning notes.\n\n# Studio #studio\n\n# Thesis #thesis\nch.2"
      start(t); ed.focusTag = "studio"
      ed.setCursor(lineEnd(2), true)              // the heading, nothing under it
      keyClick(Qt.Key_Return)
      compare(ed.focusTag, "studio", "the view stays")
      compare(row(), 3)
      verify(ed.isShown(3), "the new line is drawn")
      type("first")
      compare(ed.text, "Morning notes.\n\n# Studio #studio\nfirst\n\n# Thesis #thesis\nch.2")
      compare(ed.focusTag, "studio")
      ed.focusTag = ""
    }

    function test_focus_gives_the_day_back_for_a_folded_line() {
      start(day); ed.setCursor(lineEnd(3), true)
      ed.focusTag = "studio"
      ed.setCursor(3, true)                       // a search or a link landing in "Morning notes."
      compare(ed.focusTag, "")
      verify(ed.rowItem(0).visible)
      // A tag with nothing in the note is the whole day.
      ed.focusTag = "nothing"
      compare(ed.focusTag, "")
    }

    function test_focus_selection_stays_in_the_run() {
      start(day); ed.setCursor(lineEnd(3), true)
      ed.focusTag = "studio"
      ed.setCursor(ed.rows[2].start, true)
      keyClick(Qt.Key_End, Qt.ControlModifier | Qt.ShiftModifier)
      verify(ed.selEnd <= ed.rows[4].start + ed.rows[4].raw.length, "the selection ends where the run does")
      ed.clearSelection()
      ed.setCursor(lineEnd(3), true)
      keyClick(Qt.Key_End, Qt.ControlModifier)
      compare(row(), 4)
    }

    function test_focus_survives_a_reload_of_the_same_note() {
      start(day); ed.setCursor(lineEnd(3), true)
      ed.focusTag = "studio"
      ed.load(day + "\nmore notes")
      compare(ed.focusTag, "studio")
      verify(ed.isShown(Rows.rowAt(ed.rows, ed.cursorPosition)), "the cursor is put on a drawn line")
      ed.focusTag = ""
    }

    // A table too wide for the column even with every column given way
    // (about eight letters each) scrolls sideways in its block, every row
    // together: a sideways swipe, or Shift and the wheel; a plain wheel
    // still scrolls the note.
    function test_a_too_wide_table_scrolls_sideways() {
      var wide = "| " + ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot", "golf", "hotel", "india", "juliet"].map(function (w) { return w + "-" + w + "-" + w }).join(" | ") + " |"
      var dashes = "|" + new Array(11).join(" --- |")
      var cells = "| " + new Array(11).join("words in a cell | ").replace(/ \| $/, " |")
      var t = "above\n\n" + wide + "\n" + dashes + "\n" + cells + "\n\nbelow"
      start(t, 2)                                   // the cursor in "above": the table is drawn
      wait(50)
      var head = ed.rowItem(2), body = ed.rowItem(4)
      verify(head.tableDrawn, "the table is drawn")
      verify(head.tableReach > 0, "it is wider than the column (" + head.tableReach + ")")
      verify(head.tinfo.widths.every(function (w) { return w >= ed.cellMin - 0.5 }), "no column narrower than about eight letters")
      compare(head.tableShiftNow, 0)
      mouseWheel(head, 40, 5, -120, 0)              // a sideways swipe, to the right
      tryVerify(function () { return head.tableShiftNow > 0 }, 1000, "sideways: the table moves")
      compare(body.tableShiftNow, head.tableShiftNow, "every row of it by the same shift")
      var was = head.tableShiftNow
      mouseWheel(body, 40, 5, 0, -120, Qt.NoButton, Qt.ShiftModifier)   // Shift and the wheel, down
      tryVerify(function () { return head.tableShiftNow > was }, 1000, "Shift and the wheel move it on")
      for (var i = 0; i < 80; i++) mouseWheel(head, 40, 5, -120, 0)
      tryCompare(head, "tableShiftNow", head.tableReach, 1000, "never past its right edge")
      for (i = 0; i < 80; i++) mouseWheel(head, 40, 5, 120, 0)
      tryCompare(head, "tableShiftNow", 0, 1000, "…nor its left")
      mouseWheel(head, 40, 5, 0, -120)              // a plain wheel: the note's, not the table's
      compare(head.tableShiftNow, 0)
    }

    // Keys in a table being written (2026-12-09): Tab and Shift+Tab from
    // cell to cell, past the dashes; Tab past the last cell and Enter on the
    // last row add a row; Enter on an empty last row leaves the table.
    function test_tab_and_enter_in_a_table() {
      var t = "| a | b |\n| --- | --- |\n| one | two |"
      start(t, 1)                                       // in "a"
      keyClick(Qt.Key_Tab)
      compare(ed.cursorPosition, "| a | ".length, "to b")
      keyClick(Qt.Key_Tab)
      compare(ed.cursorPosition, "| a | b |\n| --- | --- |\n| ".length, "past the dashes, to one")
      keyClick(Qt.Key_Backtab)
      compare(ed.cursorPosition, "| a | ".length, "Shift+Tab: back to b")
      ed.setCursor(t.length - 2, true)                  // in "two"
      keyClick(Qt.Key_Tab)
      compare(ed.text, t + "\n|   |   |", "past the last cell: a row")
      compare(ed.cursorPosition, (t + "\n| ").length, "…the cursor in its first cell")
      type("x")
      compare(ed.rows[3].kind, "table")
      keyClick(Qt.Key_Return)
      compare(JSON.stringify(ed.text), JSON.stringify(t + "\n| x  |   |\n|   |   |"), "Enter on the last row: a row")
      keyClick(Qt.Key_Return)
      compare(ed.text, t + "\n| x  |   |\n", "Enter on an empty last row: out of the table")
      compare(ed.cursorPosition, ed.text.length)
      start(t, "| a | b |\n| --- | --- |\n| one | t".length)
      keyClick(Qt.Key_Return)
      compare(ed.cursorPosition, (t + "\n|   | ").length, "Enter: the same cell, a row down")
      start(t, 2)
      keyClick(Qt.Key_Return)
      compare(ed.text, t, "Enter on the header: down, nothing written")
      compare(ed.cursorPosition, "| a | b |\n| --- | --- |\n| ".length)
    }

    // A column is as wide as its words read, not as their markdown: a link's
    // address, a citation's key and bold's stars are not drawn (2026-12-09).
    function test_a_table_column_is_measured_as_drawn() {
      var url = "[site](https://example.org/a/very/long/path/that/goes/on/and/on/and/on)"
      start("above\n\n| a | b |\n| --- | --- |\n| " + url + " | x |\n\nbelow", 2)
      wait(50)
      var withLink = ed.rowItem(2).tinfo.widths[0]
      start("above\n\n| a | b |\n| --- | --- |\n| site | x |\n\nbelow", 2)
      wait(50)
      compare(Math.round(withLink), Math.round(ed.rowItem(2).tinfo.widths[0]), "as wide as “site”")
    }

    function test_a_table_that_fits_does_not_scroll() {
      start("above\n\n| a | b |\n| --- | --- |\n| one | two |\n\nbelow", 2)
      wait(50)
      var head = ed.rowItem(2)
      verify(head.tableDrawn)
      compare(head.tableReach, 0)
      mouseWheel(head, 20, 5, -120, 0)
      wait(50)
      compare(head.tableShiftNow, 0)
    }

    function test_emphasise_and_link_take_undo_snapshots() {
      start("\nhello world", 3)
      ed.emphasise("**")
      compare(ed.text, "\n**hello** world")
      ed.undo()
      compare(ed.text, "\nhello world")
      verify(!ed.spanning)

      ed.setCursor(1, true)
      keyClick(Qt.Key_Right, Qt.ShiftModifier)
      keyClick(Qt.Key_Right, Qt.ShiftModifier)
      ed.makeLink()
      compare(ed.text, "\n[he]()llo world")
      ed.undo()
      compare(ed.text, "\nhello world")
    }

    function test_single_line_copy_cut_and_paste_over_selection() {
      start("\na -> b and **bold**", 1)
      // Copy across an arrow: plain markdown `->`, never drawn `→>`.
      var f = ed.rowItem(1).field
      f.select(0, 6)
      keyClick(Qt.Key_C, Qt.ControlModifier)
      compare(ed.pasteText(), "a -> b")

      // Cut inner words of **bold**: collapses orphan markers and restores on one undo.
      f.select(13, 17)
      keyClick(Qt.Key_X, Qt.ControlModifier)
      compare(ed.pasteText(), "bold")
      compare(ed.text, "\na -> b and ")
      ed.undo()
      compare(ed.text, "\na -> b and **bold**")

      // Paste over an intra-line selection: one undo restores the replaced text.
      ed.copyText("REPLACED")
      f = ed.rowItem(1).field
      f.select(0, 6)
      keyClick(Qt.Key_V, Qt.ControlModifier)
      compare(ed.text, "\nREPLACED and **bold**")
      ed.undo()
      compare(ed.text, "\na -> b and **bold**")
    }

    function test_multiline_paste_and_enter_over_selection_are_one_undo_step() {
      start("\nalpha\nbeta\ngamma", 1)
      ed.copyText("ONE\nTWO")
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_End, Qt.ShiftModifier)
      keyClick(Qt.Key_V, Qt.ControlModifier)
      compare(ed.text, "\nONE\nTWO\ngamma")
      ed.undo()
      compare(ed.text, "\nalpha\nbeta\ngamma")

      ed.setCursor(1, true)
      keyClick(Qt.Key_Down, Qt.ShiftModifier)
      keyClick(Qt.Key_Return)
      compare(ed.text, "\n\nbeta\ngamma")
      ed.undo()
      compare(ed.text, "\nalpha\nbeta\ngamma")
    }

    // The keyboard pass (2026-11-25): PgUp and PgDn did nothing in the
    // note, a column of one-line fields none of which could page.
    function test_page_down_and_up_move_a_screen() {
      var lines = []
      for (var i = 0; i < 80; i++) lines.push("line " + i)
      ed.viewport = shown
      shown.contentY = 0
      start("\n" + lines.join("\n"), 1)
      var row0 = ed.focusedRow
      keyClick(Qt.Key_PageDown)
      var row1 = ed.focusedRow
      verify(row1 > row0 + 3 && row1 < row0 + 15, "a screen down, not the end: row " + row1)
      verify(shown.contentY > 0, "the view went with it")
      keyClick(Qt.Key_PageUp)
      verify(Math.abs(ed.focusedRow - row0) <= 1, "back a screen: row " + ed.focusedRow)
      keyClick(Qt.Key_PageUp)
      compare(ed.cursorPosition, 0, "before the first screen: the note's start")
      for (var j = 0; j < 20; j++) keyClick(Qt.Key_PageDown)
      compare(ed.cursorPosition, ed.text.length, "past the last screen: the note's end")
      ed.viewport = null
    }

    function test_shift_page_down_selects() {
      var lines = []
      for (var i = 0; i < 80; i++) lines.push("line " + i)
      ed.viewport = shown
      shown.contentY = 0
      start("\n" + lines.join("\n"), 1)
      keyClick(Qt.Key_PageDown, Qt.ShiftModifier)
      verify(ed.spanning, "a selection across lines")
      compare(ed.selStart, 1)
      keyClick(Qt.Key_PageDown, Qt.ShiftModifier)
      verify(ed.selEnd > ed.rows[10].start, "it grows by another screen")
      keyClick(Qt.Key_PageDown)
      verify(!ed.spanning, "PgDn alone lets it go")
      ed.viewport = null
    }

    // Ctrl+Del at a line's end joins the next line, as Ctrl+Backspace at
    // a line's start joins the one before (it did nothing).
    function test_ctrl_delete_at_the_end_joins_the_next_line() {
      start("\none\ntwo", 4)
      keyClick(Qt.Key_Delete, wordMod)
      compare(ed.text, "\nonetwo")
    }

    // Ctrl+A climbs only with Ctrl alone: Ctrl+Alt+A is AltGr on a
    // Windows keyboard, and Ctrl+Shift+A is not select-all anywhere.
    function test_ctrl_a_climbs_only_alone() {
      start("\nalpha beta\ngamma", 3)
      keyClick(Qt.Key_A, Qt.ControlModifier | Qt.ShiftModifier)
      verify(!ed.hasSelection(), "Ctrl+Shift+A selects nothing")
      keyClick(Qt.Key_A, Qt.ControlModifier)
      verify(ed.hasSelection(), "Ctrl+A does")
    }

    // ------------------------------------------------ the editor pass, 2026-11-27

    // Lines pasted into a private block carry its `> `: bare, the second
    // line ended the block, and every line below it was the agent's to read.
    function test_a_paste_inside_a_private_block_stays_private() {
      start("\n> [!private]\n> one\n> two\nafter")
      ed.copyText("A\nB\n> C")
      ed.setCursor(ed.text.indexOf("one") + 3, true)
      keyClick(Qt.Key_V, Qt.ControlModifier)
      compare(ed.text, "\n> [!private]\n> oneA\n> B\n> C\n> two\nafter")
      for (var k = 1; k <= 5; k++) verify(ed.rows[k].priv, "line " + k + " is still private")
      verify(!ed.rows[6].priv)
    }

    // A line from outside passes a private block whole; a private line, or
    // the block's mark, never leaves it by Alt+Up / Alt+Down.
    function test_alt_up_down_never_break_a_private_block() {
      stayed.clear()
      start("\nplain\n> [!private]\n> secret\nafter", 2)
      keyClick(Qt.Key_Down, Qt.AltModifier)
      compare(ed.text, "\n> [!private]\n> secret\nplain\nafter")
      compare(ed.cursorPosition, ed.text.indexOf("plain") + 1)
      ed.setCursor(ed.text.indexOf("secret") + 1, true)
      keyClick(Qt.Key_Down, Qt.AltModifier)
      compare(ed.text, "\n> [!private]\n> secret\nplain\nafter", "the private line stays")
      ed.setCursor(ed.text.indexOf("secret") + 1, true)
      keyClick(Qt.Key_Up, Qt.AltModifier)
      compare(ed.text, "\n> [!private]\n> secret\nplain\nafter", "above the block's mark it would be out of it")
      compare(stayed.count, 2)
      ed.setCursor(ed.text.indexOf("plain") + 1, true)
      keyClick(Qt.Key_Up, Qt.AltModifier)
      compare(ed.text, "\nplain\n> [!private]\n> secret\nafter")
    }

    // Numbers stay where they stand: the list still counts 1, 2, 3.
    function test_alt_up_keeps_a_list_numbered() {
      start("\n1. a\n2. b\n3. c")
      keyClick(Qt.Key_Up, Qt.AltModifier)
      compare(ed.text, "\n1. a\n2. c\n3. b")
      compare(ed.cursorPosition, "\n1. a\n2. c".length, "the cursor stays after the c")
      keyClick(Qt.Key_Up, Qt.AltModifier)
      compare(ed.text, "\n1. c\n2. a\n3. b")
    }

    function test_deleting_a_numbered_line_numbers_on() {
      start("\n1. a\n2. b\n3. c", 1)
      ed.selectSpan(ed.rows[2].start, ed.rows[3].start)
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\n1. a\n2. c")
    }

    // Ctrl+L over lines: every one a box, then every box ticked, then open.
    function test_ctrl_l_over_lines() {
      start("\none\ntwo\n- [ ] three", 1)
      ed.selectSpan(1, ed.text.length)
      keyClick(Qt.Key_L, Qt.ControlModifier)
      compare(ed.text, "\n- [ ] one\n- [ ] two\n- [ ] three")
      verify(ed.spanning, "the selection stays")
      keyClick(Qt.Key_L, Qt.ControlModifier)
      verify(ed.rows[1].checked && ed.rows[2].checked && ed.rows[3].checked, ed.text)
      keyClick(Qt.Key_L, Qt.ControlModifier)
      compare(ed.text, "\n- [ ] one\n- [ ] two\n- [ ] three")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      verify(ed.rows[1].checked && ed.rows[3].checked, "one undo each")
    }

    // An undo step ends where the cursor jumped, and where typing turns to
    // deleting; a long run closes at a space.
    function test_undo_steps_end_where_the_cursor_jumped() {
      start("\none\ntwo", 4)
      type("ab")
      ed.setCursor(ed.text.length, true)
      type("cd")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\noneab\ntwo")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\none\ntwo")
    }

    function test_typing_then_deleting_is_two_steps() {
      start("\n", 1)
      type("abc")
      keyClick(Qt.Key_Backspace)
      compare(ed.text, "\nab")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\nabc")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\n")
    }

    function test_a_long_run_of_typing_closes_at_a_space() {
      start("\n", 1)
      type("one")
      ed.undoRun.since = ed.undoRun.since - 4000     // as if typed for four seconds
      type(" two")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\none")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\n")
    }

    // Up and Down keep the column they began at past a short line.
    function test_up_and_down_keep_their_column() {
      start("\nthe first long line\nab\nthe third long line", 1 + 10)
      keyClick(Qt.Key_Down)
      compare(ed.focusedRow, 2)
      keyClick(Qt.Key_Down)
      compare(ed.focusedRow, 3)
      compare(Rows.columnIn(ed.rows[3], ed.cursorPosition), 10)
      keyClick(Qt.Key_Up)
      keyClick(Qt.Key_Up)
      compare(Rows.columnIn(ed.rows[1], ed.cursorPosition), 10)
      keyClick(Qt.Key_Left)                             // another key: the aim starts again, at 9
      keyClick(Qt.Key_Down)
      keyClick(Qt.Key_Down)
      compare(Rows.columnIn(ed.rows[3], ed.cursorPosition), 9)
    }

    // Ctrl and the arrows step a word the same way on every line.
    function test_ctrl_arrows_step_words_alike() {
      start("\nfoo.bar baz\n**x** foo.bar baz", 1)
      // To the next word; on a Mac, to this word's end.
      keyClick(Qt.Key_Right, wordMod)
      compare(Rows.columnIn(ed.rows[1], ed.cursorPosition), mac ? 3 : 4)
      ed.setCursor(ed.rows[2].start + 6, true)
      keyClick(Qt.Key_Right, wordMod)
      compare(Rows.columnIn(ed.rows[2], ed.cursorPosition), mac ? 9 : 10)
      start("\none\ntwo", 5)
      keyClick(Qt.Key_Left, wordMod)
      compare(ed.cursorPosition, 4, "at a line's start, to the end of the one before")
      start("\none two", 8)
      keyClick(Qt.Key_Backspace, wordMod)
      compare(ed.text, "\none ")
    }

    function test_bold_leaves_a_words_punctuation_out() {
      start("\nsay world. now", 7)
      ed.emphasise("**")
      compare(ed.text, "\nsay **world**. now")
      ed.emphasise("**")
      compare(ed.text, "\nsay world. now")
    }

    function test_bold_inside_a_bold_phrase_takes_it_off_there() {
      start("\n**one two three**", 9)                 // in "two"
      ed.emphasise("**")
      compare(ed.text, "\n**one** two **three**")
      start("\n***word***", 6)
      ed.emphasise("**")
      compare(ed.text, "\n*word*", "the italic inside stays")
    }

    function test_bold_over_lines_wraps_each_line() {
      start("\n- a\n# b", 1)
      ed.selectSpan(1, ed.text.length)
      ed.emphasise("**")
      compare(ed.text, "\n- **a**\n# **b**")
      ed.emphasise("**")
      compare(ed.text, "\n- a\n# b")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(ed.text, "\n- **a**\n# **b**", "one undo step")
    }

    // A click on a drawn table lands in the cell under it.
    function test_a_click_on_a_drawn_table_lands_in_its_cell() {
      start("\n| h1 | h2 |\n|---|---|\n| one | two |\nafter")
      var item = ed.rowItem(3)
      tryVerify(function () { return item.tableDrawn && item.height > ed.textSize && item.cellRect(9) !== null && item.cellRect(9).x > item.cellRect(3).x })
      var r = item.cellRect(9)                           // in "two"
      var p = item.mapToItem(ed, r.x + 1, r.y + r.height / 2)
      var h = ed.hitTest(p.x, p.y)
      compare(h.i, 3)
      verify(h.col >= 8 && h.col <= 11, "in the cell (" + h.col + ")")
      mouseClick(ed, p.x, p.y)
      tryCompare(ed, "focusedRow", 3)
      var col = Rows.columnIn(ed.rows[3], ed.cursorPosition)
      verify(col >= 8 && col <= 11, "the cursor in \"two\" (" + col + ")")
    }

    function test_two_tables_keep_a_cache_each() {
      start("\n| a | b |\n|---|---|\n| 1 | 2 |\n\n| c | d |\n|---|---|\n| 3 | 4 |\nafter")
      tryVerify(function () { return Object.keys(ed.tableCache).length === 2 })
    }

    // What find matches: the words as drawn, mapped back to the text.
    function test_drawn_words_leave_the_markers_out() {
      start("\nread **chapter 3** and [[note|the note]]", 1)
      var d = ed.drawnWords(1)
      compare(d.text, "read chapter 3 and the note")
      compare(d.at[5], 7)
      compare(ed.drawnWords(0), null)
    }

    // An agent's file read: Enter writes nothing and makes no undo step; a
    // box is no hand to the mouse.
    function test_read_only_keys_write_nothing() {
      start("\n- [ ] one\ntwo")
      var steps = ed.undoStack.length
      ed.readOnly = true
      keyClick(Qt.Key_Return)
      keyClick(Qt.Key_Tab)
      compare(ed.text, "\n- [ ] one\ntwo")
      compare(ed.undoStack.length, steps)
      var b = ed.rowItem(1).box
      var p = b.mapToItem(ed, b.width / 2, b.height / 2)
      verify(!ed.hitTest(p.x, p.y).box, "no box to tick")
      ed.readOnly = false
    }

    // A date kept as words stays words while the line is written on: a tag
    // typed after it, a letter at a time, is the same line to `declined`.
    function test_a_date_kept_as_words_stays_words() {
      carried.clear()
      start("\n- [ ] essay by fri")
      ed.declined = { "- [ ] essay by fri": true }
      type(" #th")
      verify(carried.count >= 1, "carried")
      compare(carried.signalArguments[carried.count - 1][1], "- [ ] essay by fri #th")
      ed.declined = ({})
    }

    // The clock: a deadline's pill turns late without the line changing.
    function test_a_pill_turns_late_by_the_clock() {
      start("\n- [ ] call 📅 2099-01-01 ^d3")
      var pill = ed.rowItem(1).pill
      verify(!pill.late)
      ed.now = new Date(2099, 0, 2).getTime()
      verify(pill.late)
      ed.now = Date.now()
    }

    // Alt and a click put the cursor on the letter clicked in a link, to
    // edit it: the redraw that opens the link wrote the field's old place
    // back, and the cursor landed near the link's start whatever was clicked.
    function test_alt_click_lands_on_the_letter_in_a_link() {
      var t = "\nsee [the label](https://example.com/long/path) here"
      start(t, 1)
      var f = ed.rowItem(1).field
      // Into the link and out again, then into it at other letters: the
      // field's cursor stayed where the first visit left it.
      var cols = [5, 9, 12, 7]
      for (var k = 0; k < cols.length; k++) {
        ed.setCursor(1, true)
        wait(Qt.styleHints.mouseDoubleClickInterval + 50)
        var r = f.positionToRectangle(cols[k])
        var p = f.mapToItem(ed, r.x + 1, r.y + r.height / 2)
        mouseClick(ed, p.x, p.y, Qt.LeftButton, Qt.AltModifier)
        var got = ed.cursorPosition - ed.rows[1].start
        verify(got === cols[k] || got === cols[k] + 1, "on the letter clicked (" + got + ", not " + cols[k] + ")")
        verify(ed.rowItem(1).revealLink >= 0, "the link opened to be edited")
      }
    }

    // A day to work on a box (⏳), with no deadline, is clicked like a
    // deadline's pill: the page asks "do on?".
    function test_a_do_day_answers_a_click() {
      pillClicked.clear()
      start("\n- [ ] read ⏳ 2099-01-05\nafter")
      compare(ed.rows[1].doDay, "2099-01-05")
      var pill = ed.rowItem(1).pill
      tryVerify(function () { return pill.visible && pill.width > 0 })
      var p = pill.mapToItem(ed, pill.width / 2, pill.height / 2)
      verify(ed.hitTest(p.x, p.y).pill, "the day takes its own click")
      mouseMove(ed, p.x, p.y)
      verify(ed.pillDoOnly, "a day to do it, not a deadline")
      mouseClick(pill, pill.width / 2, pill.height / 2)
      compare(pillClicked.count, 1)
      compare(pillClicked.signalArguments[0][0], 1)
      start("\n- [x] read ⏳ 2099-01-05")
      compare(ed.rows[1].doDay, "", "a ticked box has no day to do it")
    }

    // Both days on one pill, "do Mon · due Fri" (2026-12-09): each half is
    // its own click, so the day to do it is reached once there is a deadline.
    function test_both_days_each_take_their_click() {
      var dos = 0, dues = 0
      var onDo = function () { dos++ }, onDue = function () { dues++ }
      ed.doPillClicked.connect(onDo)
      ed.datePillClicked.connect(onDue)
      start("\n- [ ] read ⏳ 2099-01-05 📅 2099-01-09 ^d7\nafter")
      verify(ed.rows[1].deadline > 0 && ed.rows[1].doDay !== "")
      verify(ed.rows[1].dueLabel.indexOf(" · ") > 0, ed.rows[1].dueLabel)
      var pill = ed.rowItem(1).pill
      tryVerify(function () { return pill.visible && pill.width > 0 })
      var p = pill.mapToItem(ed, pill.width / 2, pill.height / 2)
      mouseMove(ed, p.x, p.y)
      verify(ed.pillDual, "both days under the hand")
      mouseClick(pill, 3, pill.height / 2)
      compare(dos, 1, "the do half asks do on?")
      mouseClick(pill, pill.width - 3, pill.height / 2)
      compare(dues, 1, "the due half asks its new day")
      ed.doPillClicked.disconnect(onDo)
      ed.datePillClicked.disconnect(onDue)
    }

    // A date lit up as it is typed answers the mouse too (2026-12-09): a
    // click asks "due?" with it.
    function test_a_lit_date_answers_a_click() {
      var asked = -1
      var conn = function (i) { asked = i }
      ed.cuePillClicked.connect(conn)
      start("\n- [ ] essay")
      type(" by friday")
      verify(ed.rowItem(1).pending)
      var pill = ed.rowItem(1).pill
      tryVerify(function () { return pill.visible && pill.width > 0 })
      var p = pill.mapToItem(ed, pill.width / 2, pill.height / 2)
      verify(ed.hitTest(p.x, p.y).pill, "the lit pill takes its own click")
      mouseMove(ed, 2, 2)
      mouseMove(ed, p.x, p.y)
      verify(ed.pillPending && !ed.pillDoOnly)
      mouseClick(pill, pill.width / 2, pill.height / 2)
      compare(asked, 1)
      ed.cuePillClicked.disconnect(conn)
    }

    // Google Docs' rule: what is typed takes the emphasis of the letter on
    // its left. Before a bold word it is plain, after it bold.
    function test_typing_takes_the_emphasis_on_its_left() {
      start("\nhello **world** today", 1 + 6)            // after "hello "
      compare(ed.cursorPosition, 1 + 6, "the place before a bold word is outside it")
      type("x")
      compare(ed.text, "\nhello x**world** today")
      start("\nhello **world** today", 1 + 13)           // after "world"
      type("s")
      compare(ed.text, "\nhello **worlds** today")
    }

    // A line ending in bold has one place at its end, inside; End goes
    // there, and Left from it moves (there was a second place that looked
    // the same, and Left seemed to do nothing).
    function test_a_line_ending_in_bold_has_one_place_at_its_end() {
      start("\nhello **world**", 1)
      keyClick(Qt.Key_End)
      compare(ed.cursorPosition, 1 + 13, "End: inside the bold")
      keyClick(Qt.Key_Left)
      compare(ed.cursorPosition, 1 + 12, "Left moves a letter")
      start("\n**world** today", 1 + 2)                  // just inside the markers, before the w
      compare(ed.cursorPosition, 1, "a line's start before bold: one place, outside")
    }

    // At a bold word's end Ctrl+B steps out of it, so what is typed next is
    // plain; again, back in. At its start, into it. Inside a word it still
    // takes the word.
    function test_ctrl_b_at_a_words_edge_steps_out_or_in() {
      start("\nhello **world**", 1 + 13)
      ed.emphasise("**")
      compare(ed.text, "\nhello **world**", "nothing written")
      compare(ed.cursorPosition, 1 + 15, "past the markers")
      type("!")
      compare(ed.text, "\nhello **world**!")
      start("\nhello **world** today", 1 + 13)
      ed.emphasise("**")
      ed.emphasise("**")
      compare(ed.cursorPosition, 1 + 13, "again: back in")
      start("\nhello **world** today", 1 + 6)
      ed.emphasise("**")
      type("big ")
      compare(ed.text, "\nhello **big world** today", "at its start: into it")
      start("\nhello **world** today", 1 + 10)              // in "world"
      ed.emphasise("**")
      compare(ed.text, "\nhello world today", "inside the word: the word")
      start("\nsay ", 5)
      ed.emphasise("*")
      type("this")
      compare(ed.text, "\nsay *this*", "at a word's edge with no emphasis: a pair to type into")
    }

    // A step past hidden markers is told, since nothing on the line moves
    // (2026-12-09): out of the bold, then back into it.
    function test_a_step_over_the_markers_is_told() {
      var got = []
      var conn = function (kind, inside) { got.push(kind + (inside ? " on" : " off")) }
      ed.emphasisStepped.connect(conn)
      start("\nhello **world** today", 1 + 13)
      ed.emphasise("**")
      ed.emphasise("**")
      start("\nhello **world** today", 1 + 6)
      ed.emphasise("**")
      ed.emphasisStepped.disconnect(conn)
      compare(got.join(", "), "bold off, bold on, bold on")
    }

    // In code, front matter and a table's dashes an emphasis key writes
    // nothing (2026-12-09: Ctrl+B wrote `**` into a block of code).
    function test_no_emphasis_written_in_code() {
      start("```\nlet x = y\n```", "```\nlet x".length)
      ed.emphasise("**")
      compare(ed.text, "```\nlet x = y\n```", "the word in code")
      start("```\nlet x = y\n```", "```\nlet x = y".length)
      ed.emphasise("*")
      compare(ed.text, "```\nlet x = y\n```", "a pair at its end")
      start("---\ntitle: a\n---\nwords", "---\ntitle".length)
      ed.emphasise("**")
      compare(ed.text, "---\ntitle: a\n---\nwords", "front matter")
      start("\nwords here", 3)
      ed.emphasise("**")
      compare(ed.text, "\n**words** here", "prose as before")
    }

    // The same for italic, struck and code.
    function test_the_rule_holds_for_every_kind() {
      var kinds = [["*", "italic"], ["~~", "strike"], ["`", "code"]]
      for (var k = 0; k < kinds.length; k++) {
        var m = kinds[k][0]
        var t = "\nhello " + m + "world" + m + " today"
        start(t, 1 + 6)
        type("x")
        compare(ed.text, "\nhello x" + m + "world" + m + " today", kinds[k][1] + ": before, outside")
        start(t, 1 + 6 + m.length + 5)
        type("s")
        compare(ed.text, "\nhello " + m + "worlds" + m + " today", kinds[k][1] + ": after, inside")
      }
    }

    // A keystroke redraws its own line, not the others; a line that changes
    // kind with the same words (a fence opened above it) is redrawn.
    function test_typing_redraws_only_what_changed() {
      start("\nfirst **bold**\nsecond")
      var other = ed.rowItem(1).field
      var was = other.shown
      other.shown = "untouched"
      type("!")
      compare(other.shown, "untouched", "the line above was not drawn again")
      other.shown = was
      start("\n\n**x**", 1)
      verify(ed.rowItem(2).field.textFormat === TextEdit.RichText)
      type("```")
      compare(ed.rows[2].kind, "code")
      verify(ed.rowItem(2).field.textFormat === TextEdit.PlainText, "drawn as code now")
    }

    // Retyping a numbered item to a heading resets numbering after the heading.
    function test_retype_numbered_to_heading_breaks_list() {
      start("1. first\n2. second\n3. third", "1. first\n".length + 3)
      type("## ")
      compare(ed.text, "1. first\n## second\n3. third", "numbering does not continue across a heading")
    }
    // A bare @key is a citation once the library is read (2026-12-09).
    // Read after the note was drawn, its row was left as written while the
    // reading "Gero (1996)" was drawn over it: the row redrew only when it
    // had links already, and it had none until then.
    function test_a_bare_key_known_late_is_drawn_once() {
      ed.citePaper = function (k) { return k === "gero1996" ? { label: "Gero 1996", authors: "Gero", year: "1996" } : null }
      ed.citeKnown = function (k) { return k === "gero1996" }
      try {
        ed.load("As @gero1996 argues\nmore")
        var row = ed.rowItem(0)
        compare(row.links.length, 0, "the library not read: a word")
        compare(row.citeViews.length, 0)
        Cites.knowKeys(function (k) { return k === "gero1996" })
        ed.resolveVersion++
        tryCompare(row, "rich", true)
        compare(row.citeViews.length, 1, "read: a citation")
        compare(row.field.textFormat, TextEdit.RichText, "its letters hidden under the reading, not drawn as written")
        verify(row.field.text.indexOf("font-size:1px") >= 0, "the key's letters drawn to nothing")
        compare(row.plain(), "As @gero1996 argues")
      } finally {
        Cites.knowKeys(null)
        ed.resolveVersion++
        ed.citePaper = null
        ed.citeKnown = null
      }
    }
    // A citation opened to be edited (F2, Alt+click): a bracketed one with
    // the cursor before its `]`, a bare `@key` after its key, not inside it
    // (2026-12-09), written out while the cursor stays there.
    function test_a_citation_opened_to_edit() {
      Cites.knowKeys(function (k) { return k === "gero1996" })
      try {
        start("As @gero1996 argues and [@gero1996] too", 0)
        verify(ed.editCite(0, 4))
        compare(ed.cursorPosition, "As @gero1996".length, "after the bare key")
        compare(ed.rowItem(0).revealLink, 3, "written out")
        var b = ed.text.indexOf("[@gero1996]")
        verify(ed.editCite(0, b))
        compare(ed.cursorPosition, b + "[@gero1996".length, "before the bracket's ]")
        compare(ed.rowItem(0).revealLink, b)
        compare(ed.text, "As @gero1996 argues and [@gero1996] too")
      } finally {
        Cites.knowKeys(null)
        ed.openCite = -1
      }
    }
    // A citation in a drawn table reads as it does on a line, "(Gero
    // 1996, p. 3)", not as its key (2026-12-09); a click after it in its
    // cell still lands on the word clicked.
    function test_a_citation_in_a_drawn_table_reads_as_the_paper() {
      ed.citePaper = function (k) { return k === "gero1996" ? { label: "Gero 1996", authors: "Gero", year: "1996" } : null }
      try {
        start("\n| who | what |\n|---|---|\n| [@gero1996, p. 3] then | x |\nafter", 0)
        var item = ed.rowItem(3)
        var col = ed.rows[3].body.indexOf("then") + 2   // in "then"
        tryVerify(function () { return item.tableDrawn && item.height > ed.textSize && item.cellRect(col) !== null })
        var cell = findChild(item, "cell0")
        verify(cell.getText(0, cell.length).indexOf("(Gero 1996, p. 3) then") === 0, "drawn as the paper: " + cell.getText(0, cell.length))
        var r = item.cellRect(col)
        var p = item.mapToItem(ed, r.x + 1, r.y + r.height / 2)
        var h = ed.hitTest(p.x, p.y)
        compare(h.i, 3)
        verify(Math.abs(h.col - col) <= 1, "a click after it lands in \"then\" (" + h.col + " for " + col + ")")
      } finally {
        ed.citePaper = null
      }
    }

    // Find reads a citation as it is drawn, "(Gero 1996)", and by its key
    // (2026-12-09): each of those letters stands for the whole citation.
    function test_find_reads_a_citation_as_drawn() {
      ed.citePaper = function (k) { return k === "gero1996" ? { label: "Gero 1996", authors: "Gero", year: "1996" } : null }
      Cites.knowKeys(function (k) { return k === "gero1996" })
      try {
        start("\nas [@gero1996] said\nafter", 0)
        var d = ed.drawnWords(1)
        verify(d.text.indexOf("(Gero 1996)") > 0, d.text)
        var body = ed.rows[1].body
        var at = body.indexOf("[@"), end = body.indexOf("]") + 1
        var hits = Find.inWords(d, "gero 1996")
        compare(hits.length, 1)
        compare(hits[0].a, at); compare(hits[0].b, end)
        hits = Find.inWords(d, "gero")
        compare(hits.length, 1, "the label and the key: one match")
        hits = Find.inWords(d, "said")
        compare(body.slice(hits[0].a, hits[0].b), "said")
      } finally {
        Cites.knowKeys(null)
        ed.resolveVersion++
        ed.citePaper = null
      }
    }

    // A click on a link to peek leaves the cursor just past it, so it
    // stays drawn under the card (2026-12-09: the cursor inside opened it,
    // its address drawn out).
    function test_a_click_on_a_link_leaves_it_drawn() {
      linkHit.clear()
      start("\nsee [the site](https://example.org/a/very/long/path) here\nafter", 0)
      var body = ed.rows[1].body
      var p = spot(1, body.indexOf("site") + 1)
      mouseClick(ed, p.x, p.y)
      compare(linkHit.count, 1)
      var how = linkHit.signalArguments[0][2]
      compare(how.after, ed.rows[1].start + ed.rows[1].prefixLen + body.indexOf(" here"))
      ed.setCursor(how.after, true)
      compare(ed.rowItem(1).revealLink, -1, "the link stays drawn")
    }

    // A web address pasted over words makes them its link (2026-12-09);
    // over an address, or with nothing selected, it is pasted as it is.
    function test_an_address_pasted_over_words_links_them() {
      start("\nread the docs today", 1)
      var f = ed.rowItem(1).field
      f.select(5, 13)
      ed.copyText("https://example.org/docs")
      keyClick(Qt.Key_V, Qt.ControlModifier)
      compare(ed.text, "\nread [the docs](https://example.org/docs) today")
      ed.undo()
      compare(ed.text, "\nread the docs today")
      start("\nhttps://old.example.org", 1)
      ed.rowItem(1).field.select(0, ed.rows[1].body.length)
      keyClick(Qt.Key_V, Qt.ControlModifier)
      compare(ed.text, "\nhttps://example.org/docs", "an address over an address replaces it")
      start("\nplain", 6)
      keyClick(Qt.Key_V, Qt.ControlModifier)
      compare(ed.text, "\nplainhttps://example.org/docs")
    }

    // Ctrl+K over lines writes nothing and says so (2026-12-09); a
    // selection ending at the next line's start is the line before.
    function test_a_link_is_one_lines_words() {
      start("\none\ntwo\nthree", 1)
      ed.selectSpan(1, 8)
      verify(!ed.makeLink(), "over two lines: refused")
      compare(ed.text, "\none\ntwo\nthree")
      ed.selectSpan(1, 5)
      verify(ed.makeLink())
      compare(ed.text, "\n[one]()\ntwo\nthree")
    }

    // A note's undo outlives a visit elsewhere (2026-12-09): kept for the
    // last eight notes left, given back when it comes back as it was left,
    // dropped when it changed on disk meanwhile.
    function test_undo_is_kept_across_notes() {
      ed.undoKept = []
      ed.load("\nalpha", "/v/a.md")
      ed.setCursor(6, true)
      type(" one")
      compare(ed.text, "\nalpha one")
      ed.load("\nbeta", "/v/b.md")
      compare(ed.undoStack.length, 0, "another note: its own undo")
      ed.load("\nalpha one", "/v/a.md")
      verify(ed.undoStack.length > 0, "back: the steps are there")
      ed.undo()
      compare(ed.text, "\nalpha")
      ed.load("\nbeta", "/v/b.md")
      ed.load("\nalpha changed outside", "/v/a.md")
      compare(ed.undoStack.length, 0, "changed on disk: none")
      compare(ed.redoStack.length, 0)
      for (var k = 0; k < 10; k++) { ed.load("\nn" + k, "/v/n" + k + ".md"); ed.setCursor(3, true); type("x") }
      ed.load("\nx", "/v/last.md")
      verify(ed.undoKept.length <= 8, "eight at most: " + ed.undoKept.length)
      ed.undoKept = []
      ed.load("", "")
    }

    // A line that began in bold, and another note in its place: the new
    // line is drawn at its own size, not 2 px tall in the hidden marker's
    // face (2026-12-09).
    function test_a_line_after_a_bold_start_keeps_its_height() {
      start("\n**world** today", 1)
      start("\nplain words\nafter", 0)
      verify(ed.rowItem(1).height > ed.textSize, "height " + ed.rowItem(1).height)
    }

    // A right click on a box or its date: their own menu (2026-12-09).
    function test_a_right_click_on_a_box_asks_for_its_menu() {
      rowMenu.clear()
      start("\n- [ ] read ⏳ 2099-01-05\nafter", 0)
      var b = ed.rowItem(1).box
      var p = b.mapToItem(ed, b.width / 2, b.height / 2)
      verify(ed.hitTest(p.x, p.y).box, "on the box")
      mouseClick(ed, p.x, p.y, Qt.RightButton)
      compare(rowMenu.count, 1)
      compare(rowMenu.signalArguments[0][0], 1)
      compare(rowMenu.signalArguments[0][1], "box")
      var pill = ed.rowItem(1).pill
      tryVerify(function () { return pill.visible && pill.width > 0 })
      p = pill.mapToItem(ed, pill.width / 2, pill.height / 2)
      mouseClick(ed, p.x, p.y, Qt.RightButton)
      compare(rowMenu.count, 2)
      compare(rowMenu.signalArguments[1][1], "pill")
      compare(ed.text, "\n- [ ] read ⏳ 2099-01-05\nafter", "nothing ticked")
    }
  }
}
