import QtQuick
import QtTest
import "../plugin-page/Find.js" as Find

// What find in the note matches (Find.js): case and accents let go of
// both ways, every place mapped back to the line's own columns.
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_find.qml
TestCase {
  name: "Find"

  function spans(text, q) {
    return Find.inWords({ text: text }, q).map(function (m) { return text.slice(m.a, m.b) })
  }

  function test_accents_both_ways() {
    compare(spans("Über den Fluss, uber alles", "uber"), ["Über", "uber"])
    compare(spans("Über den Fluss, uber alles", "über"), ["Über", "uber"])
    compare(spans("café, Cafe, CAFÉ", "cafe"), ["café", "Cafe", "CAFÉ"])
    compare(spans("São Paulo", "sao"), ["São"])
  }

  // A letter and its accent written apart (U and a combining ¨) is one
  // letter to find, and the match takes the accent with it.
  function test_a_combining_accent() {
    var t = "Über"
    compare(spans(t, "uber"), [t])
  }

  function test_nothing_to_find() {
    compare(Find.inWords({ text: "words" }, ""), [])
    compare(Find.inWords({ text: "words" }, "zz"), [])
  }

  // A label's letters all stand for the whole span: a match in it marks
  // the citation, and its key after the label is the same match, not two.
  function test_a_label_is_its_whole_span() {
    var body = "as [@gero1996] said"
    var label = "(Gero 1996)\u0000[@gero1996]\u0000"
    var text = "as " + label + " said", at = [], to = []
    for (var i = 0; i < 3; i++) { at.push(i); to.push(i + 1) }
    for (var k = 0; k < label.length; k++) { at.push(3); to.push(14) }
    for (var j = 14; j < body.length; j++) { at.push(j); to.push(j + 1) }
    var hits = Find.inWords({ text: text, at: at, to: to }, "gero")
    compare(hits.length, 1)
    compare(body.slice(hits[0].a, hits[0].b), "[@gero1996]")
    hits = Find.inWords({ text: text, at: at, to: to }, "said")
    compare(body.slice(hits[0].a, hits[0].b), "said")
  }

  // Only a match that is the words looked for, and nothing between, is
  // replaced: never one across a bold word's markers.
  function test_plain_matches() {
    verify(Find.plain("read Über", 5, 9, "uber"))
    verify(!Find.plain("read **chapter", 0, 14, "read chapter"))
  }
}
