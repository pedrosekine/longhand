import QtQuick

// Qt.callLater for a part of the page that can be taken away before the
// call runs (a Loader turned off, a tab closed, a delegate gone). Since Qt
// 6.10 a function queued with Qt.callLater whose object is destroyed first
// is still called, in a context that is no more: "QQmlVMEMetaObject:
// Internal error - attempted to evaluate a function in an invalid context",
// and on Windows and macOS the host then dies (an access violation; exit
// -11), mostly as the dashboard closes or closeAll takes a PDF's tab
// (2026-12-07, Windows and macOS CI). Queued here, the call goes with its
// owner: this timer is its child, destroyed with it, never fired after.
//
//   Later { id: later }
//   later.call(pane.fit)            // as Qt.callLater(pane.fit)
//   later.call(root.seed, a, b)     // with arguments, as Qt.callLater takes them
//
// As Qt.callLater does, a function queued twice before it runs runs once,
// with the arguments of the last time it was queued, and in that last
// place: a, b, a runs b, then a (until 2026-12-09 it kept its first place,
// a then b, unlike Qt.callLater).
Timer {
  id: later
  interval: 0
  property var queued: []
  function call(fn) {
    var args = Array.prototype.slice.call(arguments, 1)
    later.queued = later.queued.filter(function (q) { return q.fn !== fn })
    later.queued.push({ fn: fn, args: args })
    later.start()
  }
  onTriggered: {
    var q = later.queued
    later.queued = []
    for (var i = 0; i < q.length; i++) {
      try { q[i].fn.apply(null, q[i].args) } catch (e) { console.warn("Later: " + e) }
    }
  }
}
