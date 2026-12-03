import QtQuick
import QtQuick.Controls as QC
import QtTest
import "../plugin-page"

// The bar at a list's edge (ScrollMark.qml): it loads as a Flickable's own
// (a property clashing with ScrollBar's kept the whole page from loading,
// 2026-11-25), follows the list, and shows only when there is more than
// fits. A mouse drag never pans the list (acceptedButtons: Qt.NoButton).
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_scrollmark.qml
Item {
  id: top
  width: 300
  height: 300

  // What the bar reads from the page.
  Item {
    id: stubPage
    property bool handOn: true
    property color faint: "gray"
    property color foreground: "black"
    function sp(n) { return n }
  }

  Flickable {
    id: f
    width: 300
    height: 300
    contentWidth: 300
    contentHeight: 3000
    acceptedButtons: Qt.NoButton
    boundsBehavior: Flickable.StopAtBounds
    QC.ScrollBar.vertical: ScrollMark { id: bar; page: stubPage }
    Rectangle { width: 300; height: 3000; color: "white" }
  }

  // A list made with no height yet, as a board's day column is in its
  // first frame: it grows into a height its few cards fit in.
  Component {
    id: growing
    Flickable {
      width: 100
      height: 0
      contentWidth: 100
      contentHeight: 40
      QC.ScrollBar.vertical: ScrollMark { page: stubPage }
      Rectangle { width: 100; height: 40 }
    }
  }

  // A column of wrapped words that fills its list, but the bar's room
  // (2026-12-02: the board's cards ran their border under the bar).
  Component {
    id: wrapping
    Flickable {
      id: wf
      property alias words: words
      width: 120
      height: 100
      contentWidth: width
      contentHeight: words.implicitHeight
      QC.ScrollBar.vertical: ScrollMark { id: wbar; page: stubPage }
      Text { id: words; width: wf.width - wbar.lane; wrapMode: Text.WordWrap; text: "" }
    }
  }

  TestCase {
    name: "ScrollMark"
    when: windowShown

    function test_it_follows_the_list() {
      verify(bar.upright)
      f.contentY = 0
      compare(bar.position, 0)
      f.contentY = 1350
      fuzzyCompare(bar.position, 0.45, 0.001)
      fuzzyCompare(bar.size, 0.1, 0.001)
    }

    function test_nothing_at_rest() {
      f.contentY = 0
      wait(250)
      verify(!bar.shown)
    }

    // 2026-12-02: each day column of the board, made again on every save,
    // drew its bar the whole height of the column for a moment, fading:
    // made with no height, the list looked longer than its view.
    function test_no_line_while_a_new_list_finds_its_height() {
      var g = createTemporaryObject(growing, top)
      var mark = g.QC.ScrollBar.vertical.contentItem.children[0]
      g.height = 300
      for (var i = 0; i < 8; i++) {
        compare(mark.opacity, 0, "a list that fits never shows a line")
        wait(25)
      }
    }

    function test_a_mouse_drag_does_not_pan() {
      f.contentY = 0
      mouseDrag(f, 150, 250, 0, -200)
      compare(f.contentY, 0)
    }

    // What fills a list leaves the bar its room while the bar is drawn,
    // and has it back when it is not: and the two never chase each other
    // (narrower words are taller, so the bar stays).
    function test_what_fills_a_list_leaves_the_bar_its_room() {
      var w = createTemporaryObject(wrapping, top)
      var b = w.QC.ScrollBar.vertical
      w.words.text = "a few words"
      wait(50)
      verify(!b.needed, "it fits: no bar")
      compare(b.lane, 0)
      compare(w.words.width, 120)
      w.words.text = Array(60).join("words that wrap ")
      wait(50)
      verify(b.needed, "more than fits: the bar")
      compare(b.lane, 10)
      compare(w.words.width, 110, "the words leave its room")
      var mark = b.contentItem.children[0]
      var drawnLeft = mark.mapToItem(w, 0, 0).x
      verify(w.words.x + w.words.width <= drawnLeft, "nothing drawn under the line: " + (w.words.x + w.words.width) + " ≤ " + drawnLeft)
      w.words.text = "a few words"
      wait(50)
      verify(!b.needed)
      compare(w.words.width, 120, "and have it back")
    }
  }
}
