import QtQuick
import QtQuick.Pdf
import QtTest
import "../plugin-page/PdfPlaces.js" as Places

// A PDF's contents (PdfPlaces.outline): read from QtQuick.Pdf's bookmarks.
// Apart from tst_pdfplaces.qml because the module is not everywhere the
// suite runs: Arch has it only with qt6-webengine (tests/run_all.py skips
// this file where Qt has no QtQuick/Pdf).
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_pdfoutline.qml
TestCase {
  name: "PdfOutline"
  // `T`, the contents (2026-12-09): the outline of a PDF that has one, read
  // flat, each heading with its depth, its page and how far down it is.
  PdfDocument { id: outlined; source: Qt.resolvedUrl("fixtures/outline.pdf") }
  PdfDocument { id: bare; source: Qt.resolvedUrl("fixtures/plain.pdf") }
  Component { id: bookmarks; PdfBookmarkModel {} }

  function test_contents_from_the_outline() {
    tryCompare(outlined, "status", PdfDocument.Ready)
    var m = bookmarks.createObject(null, { document: outlined })
    var rows = Places.outline(m, 0)
    compare(rows.map(function (r) { return r.title }), ["Introduction", "Background", "Methods"])
    compare(rows.map(function (r) { return r.level }), [0, 1, 0])
    compare(rows.map(function (r) { return r.page }), [0, 0, 1])
    // From the page's top: /XYZ 72 720 on a page 792 high is 72 down.
    fuzzyCompare(rows[0].y, 72, 1)
    verify(rows[1].y > rows[0].y)
    compare(Places.outline(m, 2).length, 2)
    m.destroy()
  }

  function test_no_outline_no_contents() {
    tryCompare(bare, "status", PdfDocument.Ready)
    var m = bookmarks.createObject(null, { document: bare })
    compare(Places.outline(m, 0), [])
    m.destroy()
  }
}
