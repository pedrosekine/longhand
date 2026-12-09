import QtQuick
import qs.Commons

// Moved out of Page.qml on 2026-12-09 (the split of the page into its
// parts): the tabs bar above the sheet. `page` is the page.
//
// Tabs (above, tabsOn): one for the note, one for the sheet beside it,
// over the pane they share; the one shown is lit, a click shows the
// other (the keys with it).
Rectangle {
  id: tabsBar
  required property Item page
  visible: page.tabsBar && !!page.tabsSpan
  x: page.tabsSpan ? page.tabsSpan.x : 0
  y: page.alongside ? 0 : page.sheetMargin
  width: page.tabsSpan ? page.tabsSpan.width : 0
  height: page.tabsH
  z: 44
  color: page.sunk
  // Many tabs share the bar's width, each name shorter, never past it.
  clip: true
  // The tabs by id, changed only when one opens or closes: a tab shown
  // or its page kept makes a new tabsList, and its own model would
  // build every tab again.
  property var tabIds: []
  function syncTabs() {
    var ids = page.tabsList.map(function (t) { return t.id })
    if (ids.join("\n") !== tabsBar.tabIds.join("\n")) tabsBar.tabIds = ids
  }
  Connections { target: page; function onTabsListChanged() { tabsBar.syncTabs() } }
  Component.onCompleted: tabsBar.syncTabs()
  // A write that did not land, said for as long as it lasts: the bar
  // gives it room before the tabs (2026-12-09, the review: in passing,
  // with the tabs wide, it had no room and was never seen).
  readonly property string unsaved: page.noteService.stalled ? "not saved yet: writing it again" : ""
  readonly property real saysRoom: tabsBar.unsaved !== "" ? Math.min(tabsSays.implicitWidth, tabsBar.width / 2) + page.sp(28) : page.sp(30)
  readonly property int wordMax: {
    var n = Math.max(1, tabsBar.tabIds.length)
    var room = tabsBar.width - page.sp(12) - tabsBar.saysRoom - n * (page.sp(24) + page.sp(4)) - (n - 1) * page.sp(22)
    return Math.max(page.sp(80), Math.min(page.sp(n > 3 ? 150 : 260), Math.floor(room / n)))
  }
  // The tab shown, scrolled into view when the tabs are more than the bar.
  function keepInView(item) {
    var at = item.x, end = item.x + item.width
    if (at < tabsFlick.contentX) tabsFlick.contentX = at
    else if (end > tabsFlick.contentX + tabsFlick.width) tabsFlick.contentX = end - tabsFlick.width
  }
  Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: page.border }
  // Past the bar's width the tabs scroll, the one shown kept in view
  // (2026-12-09, the review: they were squeezed, then cut off).
  Flickable {
    id: tabsFlick
    x: page.sp(12)
    width: Math.max(0, Math.min(tabsRow.width, tabsBar.width - x - tabsBar.saysRoom))
    height: parent.height
    contentWidth: tabsRow.width
    contentHeight: height
    flickableDirection: Flickable.HorizontalFlick
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentWidth > width
    clip: true
    onWidthChanged: { var t = tabsRow.shownTab; if (t) tabsBar.keepInView(t) }
    WheelHandler {
      enabled: tabsFlick.interactive
      onWheel: function (e) {
        var d = e.angleDelta.x !== 0 ? e.angleDelta.x : e.angleDelta.y
        tabsFlick.contentX = Math.max(0, Math.min(tabsFlick.contentWidth - tabsFlick.width, tabsFlick.contentX - d / 2))
      }
    }
    Row {
      id: tabsRow
      height: parent.height
      spacing: page.sp(4)
      property Item shownTab: null
      Repeater {
        model: tabsBar.tabIds
        Rectangle {
          id: tabBox
          required property string modelData
          readonly property var tab: page.tabsList.filter(function (t) { return t.id === tabBox.modelData })[0] || { id: tabBox.modelData, name: "" }
          readonly property bool on: page.tabShown(tab)
          readonly property bool sheetTab: !!tab.sheet
          Later { id: tabLater }   // its own: the tab can go before it runs
          onOnChanged: if (on) { tabsRow.shownTab = tabBox; tabLater.call(function () { tabsBar.keepInView(tabBox) }) }
          Component.onCompleted: if (on) { tabsRow.shownTab = tabBox; tabLater.call(function () { tabsBar.keepInView(tabBox) }) }
          height: tabsRow.height
          width: tabWord.width + page.sp(24) + (sheetTab ? tabClose.width + page.sp(6) : 0)
          color: on ? (sheetTab && page.beside && page.beside.kind === "pdf" ? page.sunk : page.sheetColor) : "transparent"
          Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 2; color: page.accent; visible: parent.on }
          Text {
            id: tabWord
            x: page.sp(12)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            elide: Text.ElideRight
            width: Math.min(implicitWidth, tabsBar.wordMax)
            text: tabBox.tab.name
            color: tabArea.containsMouse && !tabCloseArea.containsMouse && page.handOn ? page.accent : parent.on ? page.foreground : page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          MouseArea {
            id: tabArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: function (mouse) {
              var m = tabBox.tab
              // A middle click closes a paper's tab, as a browser's does.
              if (mouse.button === Qt.MiddleButton) { if (m.sheet) page.closeBeside(m.id); return }
              if (m.sheet) page.showBeside(m.id, true); else page.focusCenter()
            }
          }
          // Its ×: shown on the tab lit or under the hand (2026-12-07, the
          // review: a mouse could not close a tab).
          Text {
            id: tabClose
            objectName: "tabClose"
            visible: parent.sheetTab
            // Under the hand on its own × too: that one takes the hover
            // from the tab's, and the × went as it was reached.
            opacity: parent.on || tabArea.containsMouse || tabCloseArea.containsMouse ? 1 : 0
            anchors.right: parent.right
            anchors.rightMargin: page.sp(10)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "×"
            color: tabCloseArea.containsMouse && page.handOn ? page.accent : page.dim
            font.family: page.fontFamily
            font.pixelSize: page.fs(Style.font.body)
            MouseArea {
              id: tabCloseArea
              anchors.fill: parent
              anchors.margins: -page.sp(4)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: page.closeBeside(tabBox.modelData)
            }
            Tip { host: page; shown: tabCloseArea.containsMouse; text: page.tip("Close this tab (Back opens it again)", "besideClose") }
          }
          Tip {
            host: page
            shown: tabArea.containsMouse && !tabCloseArea.containsMouse
            text: tabBox.sheetTab ? page.tips([["Show it, the keys in it", "paneRight"], ["The next tab, the one before", "tabNext"], ["Back to the note", "besideOut"], ["Close it (middle click too)", "besideClose"]])
              : page.tips([["Show the note, the keys in it", "paneLeft"]])
          }
        }
      }
    }
  }
  // The way between the tabs at rest; what the page says in passing
  // while it speaks, quietly, where nothing else stands; a write that did
  // not land before either, in the colour of what is wrong.
  Text {
    id: tabsSays
    objectName: "tabsSays"
    anchors.right: parent.right
    anchors.rightMargin: page.sp(14)
    anchors.verticalCenter: parent.verticalCenter
    width: tabsBar.unsaved !== "" ? Math.min(implicitWidth, tabsBar.width / 2)
      : Math.min(implicitWidth, Math.max(0, parent.width - tabsFlick.x - tabsFlick.width - page.sp(30)))
    elide: Text.ElideRight
    horizontalAlignment: Text.AlignRight
    textFormat: Text.PlainText
    text: tabsBar.unsaved !== "" ? tabsBar.unsaved
      : page.status !== "" ? page.status : page.keyName("tabNext") + " the next tab"
    color: tabsBar.unsaved !== "" ? page.urgent : page.status !== "" ? page.dim : page.faint
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.caption)
  }
}
