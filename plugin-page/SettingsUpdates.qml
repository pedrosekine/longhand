import QtQuick
import qs.Commons
import qs.Ui
import "Notes.js" as Notes

// Settings → Updates (2026-11-29; Updates.qml, tools/updates.py; rebuilt
// 2026-12-05 with the update card). Three rows of Settings' list
// (Page.qml, settingsKinds):
// - "version": where this Longhand stands: a newer one out (its headline,
//   What's new, Update now), or the newest (Look now). Enter:
//   what's new; Ctrl+R: look now.
// - "updateMode": how it updates (2026-12-09): tell me (the line under
//   the date, as before), get it ready (downloaded in the background, one
//   restart to finish), install on quit (got ready, installed when
//   Longhand quits; on Omarchy when the page is put away). ←→ or Enter.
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
  // A row as the others are (2026-12-05, Pedro: a card holding the row and
  // a download mark read as a card in a card): its words say it, and
  // Update now is the one filled button on the page.
  SettingRow {
    id: versionRow
    page: sec.page
    kind: "version"
    label: sec.up.newer ? sec.up.latest + (sec.up.isReady ? " is ready. You have " : " is out. You have ") + sec.up.version + "."
      : "Longhand " + (sec.up.version !== "" ? sec.up.version : "(version unknown)")
        + (sec.up.status && sec.up.status.latest && !sec.up.status.error ? ", the newest" : "")
    hint: {
      var about = sec.up.newer ? (sec.newest && sec.newest.title ? sec.newest.title : "")
        : sec.mine && sec.mine.title ? sec.mine.title : ""
      var look = sec.up.looking ? "Looking…"
        : sec.up.newer && sec.up.isReady ? (sec.up.mode === "quit" ? (page.inShell ? "It installs when you put the page away" : "It installs when you quit Longhand")
          : page.inShell ? "Downloaded: the update takes a few seconds" : "Downloaded: one restart to finish")
        : sec.up.newer && sec.up.preparing ? "Downloading in the background…"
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
      text: sec.up.updating ? "Updating…" : sec.up.isReady && !page.inShell ? "Restart to update" : "Update now"
      tip: page.inShell ? "The page reloads by itself once it is done" : "Longhand quits, updates and opens again; what you typed is saved first"
      onClicked: { page.settingsFocus = page.settingsAt("version"); if (!sec.up.updating) page.startUpdate() }
    }
  }

  // ------------------------------------------------ how it updates
  SettingRow {
    page: sec.page
    kind: "updateMode"
    hint: {
      var m = page.updateMode
      if (m === "ready") return "A new version downloads in the background once the daily look sees it, kept apart from the one you are using. "
        + (page.inShell ? "Updating then takes a few seconds: the page reloads by itself." : "Updating then is one restart, with nothing to wait for.")
      if (m === "quit") return "A new version downloads in the background, then installs "
        + (page.inShell ? "the next time you put the page away: it reloads out of sight." : "when you quit Longhand (its menu's Quit), and is there the next time it opens.")
        + " What's new shows when you are back."
      return "A quiet line under the date says a new version is out. Nothing is downloaded until you choose to update."
    }
    onChosen: sec.sheet.focusActive()
    onFocused: function (it) { sec.sheet.rowFocused(it) }
    SettingChoice {
      page: sec.page
      options: [{ value: "tell", text: "Tell me" }, { value: "ready", text: "Get it ready" },
                { value: "quit", text: page.inShell ? "Install on close" : "Install on quit" }]
      current: page.updateMode
      tip: "How a new version reaches you (←→ on its row)"
      onPicked: function (v) { page.settingsFocus = page.settingsAt("updateMode"); page.setUpdateMode(v); sec.sheet.focusActive() }
    }
  }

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
