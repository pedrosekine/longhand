import QtQuick
import qs.Commons
import qs.Ui
import "Notes.js" as Notes

// Settings → Updates (2026-11-29; Updates.qml, tools/updates.py; rebuilt
// 2026-12-05 with the update card). Three rows of Settings' list
// (Page.qml, settingsKinds):
// - "version": where this Longhand stands, on a card of its own: a newer
//   one out (its headline, What's new, Update now), or the newest. Enter:
//   what's new; Ctrl+R: look now.
// - "updateCheck": the daily look, said as it is (one request to GitHub,
//   nothing about you in it) so it can be turned off knowingly. Enter: on
//   or off.
// - "history": the recent versions, a line each (its headline), each
//   opening its card; Enter opens this one's, where ←→ step through them.
Column {
  id: sec
  required property Item page
  required property Item sheet          // Settings' sheet: its focus and its scrolling
  readonly property var up: page.updates
  readonly property var hist: up.status && up.status.history ? up.status.history : []
  readonly property var newest: sec.hist.length > 0 ? sec.hist[0] : null
  readonly property var mine: {
    for (var i = 0; i < sec.hist.length; i++) if (sec.hist[i].mine) return sec.hist[i]
    return null
  }
  readonly property string when: up.status ? Notes.looked(up.status.checked, Date.now()) : ""
  width: parent ? parent.width : 0
  spacing: page.sp(2)

  // ------------------------------------------------ where this one stands
  Item {
    width: sec.width
    // Its own test, not the row's: a row in a hidden card reads as hidden too.
    visible: page.settingsShown("version", -1)
    height: visible ? versionRow.height + page.sp(16) : 0
    Rectangle {
      anchors.fill: parent
      anchors.leftMargin: -page.sp(12)
      anchors.rightMargin: -page.sp(12)
      radius: page.overlayRadius
      color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.03)
      border.width: 1
      border.color: sec.up.newer ? Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.45)
        : Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.12)
    }
    Rectangle {
      id: mark
      x: page.sp(4)
      anchors.verticalCenter: parent.verticalCenter
      width: page.sp(36)
      height: width
      radius: width / 2
      color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.14)
      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: sec.up.looking ? "…" : sec.up.newer ? "↓" : "✓"
        color: page.accent
        font.family: page.fontFamily
        font.weight: Font.DemiBold
        font.pixelSize: page.fs(Style.font.title)
      }
    }
    SettingRow {
      id: versionRow
      page: sec.page
      kind: "version"
      x: mark.x + mark.width + page.sp(14)
      y: page.sp(8)
      width: parent.width - x - page.sp(16)
      label: sec.up.newer ? sec.up.latest + " is out. You have " + sec.up.version + "."
        : "Longhand " + (sec.up.version !== "" ? sec.up.version : "(version unknown)")
          + (sec.up.status && sec.up.status.latest && !sec.up.status.error ? ", the newest" : "")
      hint: {
        var about = sec.up.newer ? (sec.newest && sec.newest.title ? sec.newest.title : "")
          : sec.mine && sec.mine.title ? sec.mine.title : ""
        var look = sec.up.looking ? "Looking…"
          : sec.up.status && sec.up.status.error ? "GitHub could not be reached" + (sec.when !== "" ? " (" + sec.when + ")" : "")
          : sec.when !== "" ? "Looked " + sec.when : "Not looked yet"
        return (about !== "" ? about + "  ·  " : "") + look
      }
      hintColor: sec.up.status && sec.up.status.error ? page.urgent : page.dim
      onChosen: sec.sheet.focusActive()
      onFocused: function (it) { sec.sheet.rowFocused(it) }
      PageButton {
        page: sec.page
        text: "What's new"
        key: versionRow.picked ? page.keyName("settingsChange") : ""
        tip: page.tip(sec.up.newer ? "What is new in " + sec.up.latest + ", before you update" : "What is new in this version", "settingsChange")
        onClicked: { page.settingsFocus = page.settingsAt("version"); page.changeSetting("version") }
      }
      PageButton {
        visible: !sec.up.newer
        page: sec.page
        text: "Look now"
        key: versionRow.picked ? page.keyName("settingsFetch") : ""
        tip: page.tip("Ask GitHub now: one request", "settingsFetch")
        onClicked: { page.settingsFocus = page.settingsAt("version"); page.lookForUpdate(); sec.sheet.focusActive() }
      }
      PageButton {
        visible: sec.up.newer
        page: sec.page
        primary: true
        text: sec.up.updating ? "Updating…" : "Update now"
        tip: page.inShell ? "The page reloads by itself once it is done" : "Longhand quits, updates and opens again; what you typed is saved first"
        onClicked: { page.settingsFocus = page.settingsAt("version"); if (!sec.up.updating) page.startUpdate() }
      }
    }
  }

  Item { width: 1; height: page.sp(10) }

  SettingRow {
    page: sec.page
    kind: "updateCheck"
    hint: "Once a day Longhand asks GitHub (api.github.com) which release is the newest: one request, with nothing about you, "
      + "your notes or this computer in it. A newer one is said in a quiet line under the date, and you choose when to update. "
      + "Off, it never asks unless you look now."
    onChosen: sec.sheet.focusActive()
    onFocused: function (it) { sec.sheet.rowFocused(it) }
    SettingSwitch {
      page: sec.page
      on: page.settingsData.updateCheck !== false
      tip: page.tip("The daily look: on or off", "settingsChange")
      onToggled: { page.settingsFocus = page.settingsAt("updateCheck"); page.toggleUpdateCheck(); sec.sheet.focusActive() }
    }
  }

  // ------------------------------------------------ the versions, a line each
  SettingRow {
    id: historyRow
    page: sec.page
    kind: "history"
    stacked: true
    hint: "Each opens what was new in it; in the card " + page.keyName("whatsNewOlder") + " and " + page.keyName("whatsNewNewer") + " step through them."
    onChosen: sec.sheet.focusActive()
    onFocused: function (it) { sec.sheet.rowFocused(it) }
    below: Column {
      width: historyRow.width
      Repeater {
        model: sec.hist.slice(0, 6)
        Rectangle {
          id: verRow
          required property var modelData
          required property int index
          width: parent.width
          height: verLine.implicitHeight + page.sp(16)
          radius: Style.cornerRadius
          color: verArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
          Rectangle {
            visible: verRow.index > 0
            width: parent.width
            height: 1
            color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.08)
          }
          Row {
            id: verLine
            x: page.sp(8)
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - page.sp(16)
            spacing: page.sp(14)
            Text {
              width: page.sp(64)
              textFormat: Text.PlainText
              text: verRow.modelData.tag
              color: page.foreground
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.weight: Font.DemiBold
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              width: parent.width - page.sp(64) - whenText.width - page.sp(28)
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: verRow.modelData.title || (verRow.modelData.count === 0 ? "No notes came with it"
                : verRow.modelData.count + (verRow.modelData.count === 1 ? " change" : " changes"))
              color: verArea.containsMouse && page.handOn ? page.accent : page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              id: whenText
              textFormat: Text.PlainText
              text: (verRow.modelData.mine ? "yours  ·  " : verRow.modelData.newer ? "new  ·  " : "") + (verRow.modelData.published || "")
              color: verRow.modelData.newer ? page.accent : page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
          }
          MouseArea {
            id: verArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { page.settingsFocus = page.settingsAt("history"); page.showWhatsNew("installed", verRow.modelData.tag) }
          }
        }
      }
    }
  }
}
