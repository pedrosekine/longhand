import QtQuick
import QtTest
import "../plugin-page/Notes.js" as Notes
import "../plugin-page/Shortcuts.js" as Sc

// A version's notes as What's new draws them (Notes.js, 2026-11-29): a
// release's Markdown, or CHANGELOG.md's section, a line each, its marks off.
// Run: QT_QPA_PLATFORM=offscreen qmltestrunner -input tests/tst_notes.qml
TestCase {
  name: "Notes"

  function test_headings_items_and_paragraphs() {
    var l = Notes.lines("## What's Changed\n* feat: a **new** line by @someone in https://x\n- one\n  wrapped on\n\nA paragraph\nthat goes on.\n")
    compare(l.map(function (x) { return x.kind }), ["head", "item", "item", "text"])
    compare(l[0].text, "What's Changed")
    compare(l[1].text, "feat: a new line by @someone in https://x")
    compare(l[2].text, "one wrapped on")
    compare(l[3].text, "A paragraph that goes on.")
  }

  function test_marks_off() {
    compare(Notes.plain("`longhand update` and [the page](https://x) _here_ ![pic](p.png)"), "longhand update and the page here")
    compare(Notes.plain("- [ ] essay #course due fri"), "- [ ] essay #course due fri")
    compare(Notes.lines("").length, 0)
    compare(Notes.lines(undefined).length, 0)
  }

  // The update card (2026-12-05): keys in an item's words drawn as keys,
  // nothing else of it taken for markup; the highlights split from the rest.
  function test_styled_keys() {
    var e = Qt.platform.os === "osx" ? "Cmd+E" : "Ctrl+E"     // an action's key, as this computer has it
    compare(Notes.styled("Press `Ctrl+E` <b> & go", "#ff0000"), "Press <font color=\"#ff0000\">" + e + "</font> &lt;b&gt; &amp; go")
    compare(Notes.bare("Press `Ctrl+E` now"), "Press " + e + " now")
    compare(Notes.styled(undefined, "#000"), "")
  }

  // The notes write Omarchy's keys (2026-12-09, the review: a Mac read
  // `Alt+A` where it presses Cmd+Opt+A): an action's key is drawn as it is
  // here, as this person has it; anything else as written.
  function test_keys_as_here() {
    var mac = Qt.platform.os === "osx"
    compare(Notes.bare("`Alt+A` in a project"), (mac ? "Cmd+Opt+A" : "Alt+A") + " in a project")
    compare(Notes.bare("`Ctrl+E` or `Ctrl+Tab`"), mac ? "Cmd+E or Ctrl+Tab" : "Ctrl+E or Ctrl+Tab")
    compare(Notes.bare("`W`, `@key`, `\\cite`, `Ctrl+Alt+…`"), "W, @key, \\cite, Ctrl+Alt+…")
    compare(Notes.styled("`Alt+N` <b>", "#123"), "<font color=\"#123\">" + (mac ? "Cmd+Opt+N" : "Alt+N") + "</font> &lt;b&gt;")
    Sc.load({ listGetAll: ["Ctrl+G"] })
    compare(Notes.bare("`Alt+A`"), mac ? "Cmd+G" : "Ctrl+G")
    Sc.load({})
  }

  function test_arrange() {
    var one = { tag: "v1.0.0", title: "T", count: 3, groups: [
      { name: "Highlights", items: [{ lead: "A", text: "a" }] },
      { name: "Fixed", items: [{ lead: "B", text: "b" }, { lead: "", text: "c" }] }] }
    var a = Notes.arrange([one])
    compare(a.total, 3)
    compare(a.highlights.map(function (x) { return x.lead }), ["A"])
    compare(a.rest.map(function (x) { return x.kind + ":" + (x.lead || x.text) }), ["head:Fixed", "item:B", "item:c"])
    var old = { tag: "v0.9.0", title: "", count: 1, groups: [{ name: "", items: [{ lead: "", text: "d" }] }] }
    var two = Notes.arrange([one, old])
    compare(two.total, 4)
    compare(two.rest.map(function (x) { return x.kind }), ["version", "head", "item", "item", "version", "item"])
    compare(Notes.arrange([]).highlights.length, 0)
  }

  function test_when_it_looked() {
    var now = new Date(2026, 10, 29, 15, 0).getTime()
    compare(Notes.looked(new Date(2026, 10, 29, 1, 0).getTime() / 1000, now), "today")
    compare(Notes.looked(new Date(2026, 10, 28, 23, 0).getTime() / 1000, now), "yesterday")
    compare(Notes.looked(new Date(2026, 10, 25, 9, 0).getTime() / 1000, now), "4 days ago")
    compare(Notes.looked(null, now), "")
  }
}
