import QtQuick
import QtQuick.Controls
import "Shortcuts.js" as Sc

// The page's menu on a box typed in (2026-11-25, the second mouse pass): a
// right click gives cut, copy, paste and select all, drawn as the note's
// and the chats' are (EditMenu.qml), with their keys. Qt's own menu on its
// text fields (since 6.9) is put aside: it looked like no other part of
// the page. Put it inside the field: `FieldMenu { page: …; field: parent }`.
MouseArea {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: fm
  required property Item page
  required property Item field   // a TextField, a TextArea
  property var pasteFn: null     // the box's own paste, if it has one (ChatField's: words only)
  anchors.fill: parent
  acceptedButtons: Qt.RightButton
  // Qt makes its menu when it is first asked for: asked for, then put
  // aside, it stays aside (set before that, Qt's came back). Again on each
  // right press, before Qt's own context-menu event.
  function shutQts() {
    if (!fm.field) return
    var qts = fm.field.ContextMenu.menu
    if (qts !== null) fm.field.ContextMenu.menu = null
  }
  // The box's own hover look (its edge, its fill) only while the hand is
  // on the mouse, as every hover mark on the page (docs/hints.md, D; the
  // third pass: a box under a still pointer lit while the keys typed).
  Component.onCompleted: {
    later.call(fm.shutQts)
    if (fm.field && fm.field.hoverEnabled !== undefined) fm.field.hoverEnabled = Qt.binding(function () { return fm.page.handOn })
  }

  onPressed: function (mouse) {
    fm.shutQts()
    var f = fm.field
    var p = fm.mapToItem(f, mouse.x, mouse.y)
    f.forceActiveFocus()
    // A click outside the words selected puts the cursor there, as a left
    // click would; inside, the selection stays for the menu.
    var at = f.positionAt(p.x, p.y)
    var a = Math.min(f.selectionStart, f.selectionEnd), b = Math.max(f.selectionStart, f.selectionEnd)
    if (a === b || at < a || at > b) { f.deselect(); f.cursorPosition = at }
    var has = f.selectedText !== ""
    var ro = !!f.readOnly
    fm.page.used("edit-menu", "box")
    fm.page.editMenuAt(f, p.x, p.y, [
      { text: "Cut", key: Sc.show("Ctrl+X"), enabled: has && !ro, run: function () { f.cut() } },
      { text: "Copy", key: Sc.show("Ctrl+C"), enabled: has, run: function () { f.copy() } },
      { text: "Paste", key: Sc.show("Ctrl+V"), enabled: !ro && f.canPaste, run: function () { if (fm.pasteFn) fm.pasteFn(); else f.paste() } },
      { text: "Select all", key: Sc.show("Ctrl+A"), enabled: f.length > 0, run: function () { f.selectAll() } }
    ])
  }
}
