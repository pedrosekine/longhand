import Quickshell
import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The themes, off Omarchy (Settings → Theme, 2026-11-29; themes/README.md):
// each one shown on the page as the list reaches it — by ↑↓, or the
// pointer resting on it — Enter or a click keeps it, Esc goes back to the
// one kept. Each row says what the theme does with the system's light and
// dark, and shows it: its paper, its ink and its colours, as a sample.
// Never drawn on Omarchy, where the page is Omarchy's theme. `page` is the
// page itself (its theme… functions).
BorderSurface {
  id: themeSheet
  required property Item page
  readonly property var content: page.contentItem
  property alias themeKeysRef: themeKeys

  visible: page.centerView === "settings" && page.settingsView === "theme"
  x: page.wideX
  // Making room for the sidebar slides, as Settings' main sheet does.
  Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
  y: page.alongside ? 0 : page.sheetMargin
  width: page.wideWidth
  height: page.alongside ? content.height : content.height - page.sheetMargin * 2
  radius: page.alongside ? 0 : page.overlayRadius
  color: page.background
  borderSpec: page.cardSpec
  padding: page.sheetPadding

  Item {
    id: themeKeys
    focus: true
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function (event) { if (page.themeKey(event)) event.accepted = true }
  }

  MouseArea { anchors.fill: parent; onClicked: themeKeys.forceActiveFocus() }

  // Where a person's own themes go, as the page names the config's folder.
  readonly property string ownFolder: {
    var home = (Quickshell.env("HOME") || "").replace(/[\\/]+$/, "")
    var dir = String(page.noteService.configPath).replace(/config\.json$/, "themes/")
    return home !== "" && dir.indexOf(home + "/") === 0 ? "~" + dir.slice(home.length) : dir
  }

  Item {
    anchors.fill: parent
    anchors.topMargin: themeSheet.contentTopInset
    anchors.rightMargin: themeSheet.contentRightInset
    anchors.bottomMargin: themeSheet.contentBottomInset
    anchors.leftMargin: themeSheet.contentLeftInset

    Item {
      width: Math.min(parent.width, Math.round(page.measure * 1.45))
      x: Math.round((parent.width - width) / 2)
      height: parent.height

      SettingsCrumb {
        id: themeTitle
        page: themeSheet.page
        anchors.top: parent.top
        anchors.left: parent.left
        title: "THEME"
        onBack: page.closeTheme()
      }

      Text {
        id: themeIntro
        anchors.top: themeTitle.bottom
        anchors.topMargin: page.sp(18)
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: "Each theme is shown on the page as you reach it. Enter or a click keeps it; Esc goes back to "
          + page.themeNameOf(page.themeKept) + ". Your own: a folder with an Omarchy theme's colors.toml in it, in "
          + themeSheet.ownFolder + "."
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }

      Flickable {
        id: themeFlick
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { page: themeSheet.page }
        anchors.top: themeIntro.bottom
        anchors.topMargin: page.sp(18)
        anchors.bottom: themeFoot.top
        anchors.bottomMargin: page.sp(12)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: -page.sp(10)
        anchors.rightMargin: -page.sp(10)
        clip: true
        contentWidth: width
        contentHeight: themeColumn.implicitHeight + page.sp(8)
        boundsBehavior: Flickable.StopAtBounds
        TouchScroll { flickable: themeFlick }

        Column {
          id: themeColumn
          x: page.sp(10)
          width: themeFlick.width - page.sp(20)
          spacing: page.sp(4)

          Repeater {
            model: themeSheet.visible ? page.themeList : []
            Item {
              id: themeRow
              required property var modelData
              required property int index
              readonly property bool picked: page.themeFocus === index
              readonly property bool kept: page.themeKept === modelData.id
              readonly property bool lit: picked && page.here === "center" && themeSheet.visible
              // Its colours in the system's mode now: the sample, drawn in
              // the theme's own paper whatever the page is in.
              readonly property var sample: { Commons.Color.dark; return Commons.Color.sample(modelData.id) }
              onPickedChanged: if (picked) {
                if (y < themeFlick.contentY) themeFlick.contentY = Math.max(0, y)
                else if (y + height > themeFlick.contentY + themeFlick.height) themeFlick.contentY = Math.max(0, y + height - themeFlick.height)
              }
              onLitChanged: page.selected(themeRow, "center", lit)
              Component.onCompleted: if (lit) page.selected(themeRow, "center", true)
              width: parent.width
              height: Math.max(swatch.height, themeWords.implicitHeight) + page.sp(14)

              Rectangle {
                anchors.fill: parent
                anchors.leftMargin: -page.sp(10)
                anchors.rightMargin: -page.sp(10)
                radius: Style.cornerRadius
                color: themeRow.picked ? Style.selectedFill : "transparent"
              }
              // The pointer resting on a row shows it, as ↑↓ do: only with
              // the hand on the mouse, so a row the window opens under it is
              // not tried by itself.
              HoverHandler {
                id: rowHover
                onHoveredChanged: if (hovered && page.handOn && !themeRow.picked) page.tryTheme(themeRow.index)
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: { page.keepTheme(themeRow.index) }
              }

              // The sample: the theme's paper, "Aa" in its ink, and its
              // heading, link and tick colours as three marks.
              Rectangle {
                id: swatch
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: page.sp(84)
                height: page.sp(34)
                radius: Style.cornerRadius
                color: themeRow.sample.background || page.background
                border.width: 1
                border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.18)
                Text {
                  anchors.left: parent.left
                  anchors.leftMargin: page.sp(9)
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: "Aa"
                  color: themeRow.sample.foreground || page.foreground
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.body)
                }
                Row {
                  anchors.right: parent.right
                  anchors.rightMargin: page.sp(9)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: page.sp(4)
                  Repeater {
                    model: ["accent", "blue", "green"]
                    Rectangle {
                      required property var modelData
                      width: page.sp(8); height: width; radius: width / 2
                      color: themeRow.sample[modelData] || page.accent
                    }
                  }
                }
              }

              Column {
                id: themeWords
                anchors.left: swatch.right
                anchors.leftMargin: page.sp(14)
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: page.sp(2)
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  text: themeRow.modelData.name + (themeRow.kept ? "  ·  in use" : "")
                  color: page.foreground
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.body)
                }
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  wrapMode: Text.WordWrap
                  text: page.sayModes(themeRow.modelData)
                  color: page.faint
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.caption)
                }
              }
            }
          }
        }
      }

      SettingsFoot {
        id: themeFoot
        page: themeSheet.page
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        keys: "↑↓ try a theme · Enter keeps it · Esc back to " + page.themeNameOf(page.themeKept)
      }
    }
  }
}
