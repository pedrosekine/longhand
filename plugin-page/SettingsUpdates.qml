import QtQuick
import qs.Commons
import qs.Ui
import "Notes.js" as Notes

// Settings → Updates (2026-11-29; Updates.qml, tools/updates.py): which
// Longhand this is, and the daily look for a newer one, said as it is —
// one request to GitHub, nothing about you in it — so it can be turned
// off knowingly. Two rows of Settings' list (Page.qml, settingsKinds):
// "version" (Enter: what's new; Ctrl+R: look now) and "updateCheck"
// (Enter: on or off). A section of its own since 2026-11-30 (the settings
// page), drawn as the other rows are; Settings' sheet places it.
Column {
  id: sec
  required property Item page
  required property Item sheet          // Settings' sheet: its focus and its scrolling
  readonly property var up: page.updates
  width: parent ? parent.width : 0
  spacing: page.sp(2)

  SettingRow {
    page: sec.page
    kind: "version"
    hint: sec.up.looking ? "Looking…"
      : sec.up.newer ? sec.up.latest + " is out."
      : sec.up.status && sec.up.status.error ? "GitHub could not be reached" + (when !== "" ? " (" + when + ")" : "") + "."
      : sec.up.status && sec.up.status.latest && when !== "" ? "The newest, looked " + when + "."
      : "Not looked yet."
    readonly property string when: sec.up.status ? Notes.looked(sec.up.status.checked, Date.now()) : ""
    hintColor: sec.up.newer ? page.accent : page.faint
    label: "Longhand " + (sec.up.version !== "" ? sec.up.version : "(version unknown)")
    onChosen: sec.sheet.focusActive()
    onFocused: function (it) { sec.sheet.rowFocused(it) }
    SettingLink {
      page: sec.page
      text: "look now"
      tip: page.tip("Ask GitHub now: one request", "settingsFetch")
      onClicked: { page.settingsFocus = page.settingsAt("version"); page.lookForUpdate(); sec.sheet.focusActive() }
    }
    SettingLink {
      page: sec.page
      text: sec.up.newer ? "what's new · update" : "what's new"
      tip: page.tip(sec.up.newer ? "What is new in " + sec.up.latest + ", and the update" : "What is new in this version", "settingsChange")
      onClicked: { page.settingsFocus = page.settingsAt("version"); page.changeSetting("version") }
    }
  }

  SettingRow {
    page: sec.page
    kind: "updateCheck"
    hint: "Once a day Longhand asks GitHub (api.github.com) which release is the newest: one request, with nothing about you, "
      + "your notes or this computer in it. A newer one is said in a quiet line under the date, and you choose whether to update. "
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
}
