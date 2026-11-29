import QtQuick
import QtTest
import "../plugin-page/Notes.js" as Notes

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

  function test_when_it_looked() {
    var now = new Date(2026, 10, 29, 15, 0).getTime()
    compare(Notes.looked(new Date(2026, 10, 29, 1, 0).getTime() / 1000, now), "today")
    compare(Notes.looked(new Date(2026, 10, 28, 23, 0).getTime() / 1000, now), "yesterday")
    compare(Notes.looked(new Date(2026, 10, 25, 9, 0).getTime() / 1000, now), "4 days ago")
    compare(Notes.looked(null, now), "")
  }
}
