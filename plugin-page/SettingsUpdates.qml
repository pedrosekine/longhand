import QtQuick
import qs.Commons
import qs.Ui
import "Notes.js" as Notes

// Settings → Updates (2026-11-29; Updates.qml, tools/updates.py): which
// Longhand this is, and the daily look for a newer one, said as it is —
// one request to GitHub, nothing about you in it — so it can be turned
// off knowingly. Two rows of Settings' list (Page.qml, settingsKinds):
// "version" (Enter: what's new; Ctrl+R: look now) and "updateCheck"
// (Enter: on or off). Its own file, so Settings' sheet only places it.
Column {
  id: sec
  required property Item page
  required property Item sheet          // Settings' sheet: its focus and its scrolling
  readonly property var up: page.updates
  width: parent ? parent.width : 0
  spacing: page.sp(8)

  Item { width: 1; height: page.sp(22) }

  Text {
    textFormat: Text.PlainText
    text: "Updates"
    color: page.palette.headings.length > 0 ? page.palette.headings[0] : page.accent
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.body)
  }

  Text {
    width: parent.width
    textFormat: Text.PlainText
    wrapMode: Text.WordWrap
    text: "Once a day Longhand asks GitHub (api.github.com) which release of Longhand is the newest: one request, "
      + "with nothing about you, your notes or this computer in it. When a newer one is out, a quiet line under the "
      + "date says so, and you choose whether to update. Off, it never asks unless you look now."
    color: page.faint
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.bodySmall)
  }

  SettingRow {
    page: sec.page
    kind: "version"
    onChosen: sec.sheet.focusActive()
    onFocused: function (it) { sec.sheet.ensureVisible(it) }
    Text {
      textFormat: Text.PlainText
      text: "Longhand " + (sec.up.version !== "" ? sec.up.version : "(version unknown)")
      color: page.foreground
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }
    Text {
      textFormat: Text.PlainText
      readonly property string when: sec.up.status ? Notes.looked(sec.up.status.checked, Date.now()) : ""
      text: sec.up.looking ? "looking…"
        : sec.up.newer ? sec.up.latest + " is out"
        : sec.up.status && sec.up.status.latest && when !== "" ? "the newest, looked " + when
        : "not looked yet"
      color: sec.up.newer ? page.accent : page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }
    Repeater {
      model: [{ text: sec.up.newer ? "what's new · update" : "what's new", act: "version",
                tip: page.tip(sec.up.newer ? "What is new in " + sec.up.latest + ", and the update" : "What is new in this version", "settingsChange") },
              { text: "look now", act: "look", tip: page.tip("Ask GitHub now: one request", "settingsFetch") }]
      Text {
        required property var modelData
        textFormat: Text.PlainText
        text: modelData.text
        color: verArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
        MouseArea {
          id: verArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            page.settingsFocus = page.settingsAt("version")
            if (modelData.act === "look") page.lookForUpdate(); else page.changeSetting("version")
          }
          Tip { host: page; shown: parent.containsMouse; text: modelData.tip }
        }
      }
    }
  }

  SettingRow {
    page: sec.page
    kind: "updateCheck"
    onChosen: sec.sheet.focusActive()
    onFocused: function (it) { sec.sheet.ensureVisible(it) }
    Text {
      textFormat: Text.PlainText
      text: "Look for a new version once a day: " + ((page.settingsData.updateCheck !== false) ? "On" : "Off")
      color: page.foreground
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }
    Text {
      textFormat: Text.PlainText
      text: (page.settingsData.updateCheck !== false) ? "turn off" : "turn on"
      color: checkArea.containsMouse && page.handOn ? page.accent : page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
      MouseArea {
        id: checkArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          page.settingsFocus = page.settingsAt("updateCheck")
          page.toggleUpdateCheck()
          sec.sheet.focusActive()
        }
        Tip { host: page; shown: parent.containsMouse; text: page.tip("The daily look: on or off", "settingsChange") }
      }
    }
  }
}
