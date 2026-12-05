import Quickshell
import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The themes, off Omarchy (Settings → Theme, 2026-11-29; themes/README.md):
// each one shown on the page as the list reaches it — by ↑↓, or the
// pointer resting on it — Enter or a click keeps it, Esc goes back to the
// one kept. Beside the list, a note in the theme the list is on
// (2026-12-01): its headings, ticks, links, a late date and a private
// block, at the size a note is read, since the page shown while Settings is
// open is Settings, not a note. Tab shows that note in the theme's other
// mode, light or dark. In a window too narrow for both, the list alone.
// On Omarchy too since 2026-12-05: there the list starts with following
// Omarchy, and a theme kept is the page's alone. `page` is the page itself
// (its theme… functions).
BorderSurface {
  id: themeSheet
  required property Item page
  readonly property var content: page.contentItem
  property alias themeKeysRef: themeKeys
  property alias sampleRef: sampleNote
  property alias footRef: themeFoot

  visible: page.centerView === "settings" && page.settingsView === "theme"
  // In Settings' detail, beside its rail (2026-11-30, the settings page).
  x: page.settingsSheetItem.panelX
  y: page.settingsSheetItem.panelY
  width: page.settingsSheetItem.panelWidth
  height: page.settingsSheetItem.panelHeight
  radius: 0
  color: page.background
  borderSpec: Border.none()
  padding: 0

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
    var dir = page.themesOmarchy && page.themesOwnDir !== "" ? page.themesOwnDir + "/"
      : String(page.noteService.configPath).replace(/config\.json$/, "themes/")
    return home !== "" && dir.indexOf(home + "/") === 0 ? "~" + dir.slice(home.length) : dir
  }

  Item {
    anchors.fill: parent
    anchors.topMargin: themeSheet.contentTopInset
    anchors.rightMargin: themeSheet.contentRightInset
    anchors.bottomMargin: themeSheet.contentBottomInset
    anchors.leftMargin: themeSheet.contentLeftInset

    Item {
      width: parent.width
      height: parent.height

      SettingsCrumb {
        id: themeTitle
        page: themeSheet.page
        anchors.top: parent.top
        anchors.left: parent.left
        title: "THEME"
        onBack: page.closeTheme()
      }

      // Room for the note beside the list, or the list alone.
      readonly property bool roomy: width >= page.sp(560)

      Flickable {
        id: themeFlick
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { page: themeSheet.page }
        anchors.top: themeTitle.bottom
        anchors.topMargin: page.sp(18)
        anchors.bottom: themeFoot.top
        anchors.bottomMargin: page.sp(12)
        anchors.left: parent.left
        anchors.leftMargin: -page.sp(10)
        width: (parent.roomy ? page.sp(240) : parent.width) + page.sp(20)
        clip: true
        contentWidth: width
        contentHeight: themeColumn.implicitHeight + ownWords.implicitHeight + makeLink.height + page.sp(34)
        boundsBehavior: Flickable.StopAtBounds
        TouchScroll { flickable: themeFlick }

        Column {
          id: themeColumn
          x: page.sp(10)
          width: themeFlick.width - page.sp(20)
          spacing: page.sp(2)

          Repeater {
            model: themeSheet.visible ? page.themeList : []
            Item {
              id: themeRow
              required property var modelData
              required property int index
              readonly property bool picked: page.themeFocus === index
              readonly property bool kept: page.themeKept === modelData.id
              readonly property bool lit: picked && page.here === "center" && themeSheet.visible
              // Its colours in the system's mode now, for the row's marks.
              readonly property var sample: { page.systemDark; page.omarchyThemes; return page.themeSample(modelData.id) }
              onPickedChanged: if (picked) {
                if (y < themeFlick.contentY) themeFlick.contentY = Math.max(0, y)
                else if (y + height > themeFlick.contentY + themeFlick.height) themeFlick.contentY = Math.max(0, y + height - themeFlick.height)
              }
              onLitChanged: page.selected(themeRow, "center", lit)
              Component.onCompleted: if (lit) page.selected(themeRow, "center", true)
              width: parent.width
              height: themeName.implicitHeight + page.sp(14)

              Rectangle {
                anchors.fill: parent
                anchors.leftMargin: -page.sp(10)
                anchors.rightMargin: -page.sp(10)
                radius: Style.cornerRadius
                color: themeRow.picked ? page.selectedFill : "transparent"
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

              // The row: the name, what it is (in use, yours, one mode only),
              // and the theme's heading, link and tick colours as three marks.
              Item {
                anchors.left: parent.left
                anchors.right: themeDots.left
                anchors.rightMargin: page.sp(8)
                anchors.verticalCenter: parent.verticalCenter
                height: themeName.implicitHeight
                clip: true
                Text {
                  id: themeName
                  anchors.left: parent.left
                  width: Math.min(implicitWidth, Math.max(page.sp(40), parent.width - (themeBadge.text !== "" ? Math.min(themeBadge.implicitWidth, Math.round(parent.width * 0.45)) + page.sp(6) : 0)))
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  text: themeRow.modelData.name
                  color: page.foreground
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.body)
                }
                Text {
                  id: themeBadge
                  anchors.left: themeName.right
                  anchors.leftMargin: page.sp(6)
                  anchors.right: parent.right
                  anchors.baseline: themeName.baseline
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  // On Omarchy each theme has one mode and most are dark:
                  // only a light one says so, and following names what is set.
                  text: [themeRow.modelData.follow ? page.omarchyNow : "",
                         themeRow.kept ? "in use" : "", themeRow.modelData.own ? "yours" : "",
                         themeRow.modelData.follow || (themeRow.modelData.light && themeRow.modelData.dark) ? ""
                           : page.themesOmarchy ? (themeRow.modelData.dark ? "" : "light")
                           : themeRow.modelData.dark ? "dark only" : "light only"]
                    .filter(function (w) { return w !== "" }).join(" · ")
                  color: page.faint
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.caption)
                }
              }
              Row {
                id: themeDots
                anchors.right: parent.right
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
          }
        }

        // Your own (2026-12-05): made from the theme picked, by Ctrl+E or
        // the button, into a folder of the person's; or a folder put there
        // by hand, an Omarchy theme's colors.toml in it. One line says where.
        SettingLink {
          id: makeLink
          x: page.sp(10)
          y: themeColumn.implicitHeight + page.sp(14)
          page: themeSheet.page
          readonly property var at: page.themeAtFocus
          readonly property bool mine: !!(at && at.own && at.source !== "omarchy")
          text: mine ? "edit this one" : "make your own from this one"
          tip: page.tip(mine ? "Its file, opened to edit" : "A copy of its colours, yours to change, its file opened to edit", "themeMake")
          onClicked: { page.makeTheme(); themeKeys.forceActiveFocus() }
        }
        Text {
          id: ownWords
          x: page.sp(10)
          y: makeLink.y + makeLink.height + page.sp(8)
          width: themeColumn.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: "Your own go in " + themeSheet.ownFolder + ": a folder with a light.toml and a dark.toml, or an Omarchy theme's colors.toml"
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }

      // The note, in the theme the list is on: drawn with the page's own
      // roles (ThemeColors.qml) in the mode the page is in, or with the
      // same roles worked out from the theme's other file after Tab.
      ThemeColors {
        id: otherPal
        given: true
        keys: themeSheet.visible && page.themeSampleFlipped && page.themeAtFocus
          ? page.themeSample(page.themeAtFocus.id, page.themeSampleDark) : ({})
      }
      Rectangle {
        id: sampleNote
        readonly property var pal: page.themeSampleFlipped ? otherPal : page.themePal
        readonly property int size: Math.round(page.textSize * 0.9)
        visible: parent.roomy
        anchors.top: themeFlick.top
        anchors.bottom: themeFlick.bottom
        anchors.left: themeFlick.right
        anchors.leftMargin: page.sp(14)
        anchors.right: parent.right
        radius: page.overlayRadius
        clip: true
        color: pal.background
        border.width: 1
        border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)

        // The modes the theme has, the one drawn lit; a click on the other
        // shows it, as Tab does.
        Row {
          id: modeChips
          anchors.top: parent.top
          anchors.right: parent.right
          anchors.margins: page.sp(10)
          spacing: page.sp(2)
          z: 1
          Repeater {
            model: page.themeBoth ? ["dark", "light"] : [page.themeShownDark ? "dark only" : "light only"]
            Rectangle {
              required property var modelData
              readonly property bool lit: !page.themeBoth || (modelData === "dark") === page.themeSampleDark
              width: chipWord.implicitWidth + page.sp(14)
              height: chipWord.implicitHeight + page.sp(6)
              radius: height / 2
              color: lit && page.themeBoth ? Qt.rgba(sampleNote.pal.foreground.r, sampleNote.pal.foreground.g, sampleNote.pal.foreground.b, 0.14) : "transparent"
              Text {
                id: chipWord
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: parent.modelData
                color: parent.lit && page.themeBoth ? sampleNote.pal.foreground : sampleNote.pal.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              MouseArea {
                anchors.fill: parent
                enabled: page.themeBoth && !parent.lit
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: { page.themeFlip = !page.themeFlip; themeKeys.forceActiveFocus() }
              }
            }
          }
        }

        Column {
          id: sampleWords
          readonly property color ink: sampleNote.pal.foreground
          readonly property var heads: sampleNote.pal.headings
          function hex(c) { return String(c) }
          x: page.sp(26)
          y: page.sp(22)
          width: Math.min(parent.width - page.sp(52), page.sp(520))
          spacing: page.sp(6)

          Text {
            width: Math.max(page.sp(80), parent.width - Math.max(0, modeChips.width - page.sp(12)))
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: "Morning pages"
            color: sampleWords.heads[0]
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.weight: Font.DemiBold
            font.pixelSize: Math.round(sampleNote.size * 1.7)
          }
          Text {
            width: parent.width
            textFormat: Text.StyledText
            wrapMode: Text.WordWrap
            text: "Walked to the library before the rain. The outline for chapter four is "
              + "<font color='" + sampleWords.hex(sampleNote.pal.blueText) + "'><u>nearly there</u></font>."
            color: sampleWords.ink
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: sampleNote.size
            lineHeight: 1.15
          }
          Text {
            topPadding: page.sp(6)
            textFormat: Text.PlainText
            text: "Today"
            color: sampleWords.heads[1]
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.weight: Font.DemiBold
            font.pixelSize: Math.round(sampleNote.size * 1.4)
          }
          Repeater {
            model: [
              { done: true, words: "<s>Send the outline</s>" },
              { done: false, words: "Read the <font color='" + sampleWords.hex(sampleNote.pal.blueText) + "'><u>reading list</u></font>" },
              { done: false, words: "Renew the library card <font color='" + sampleWords.hex(sampleNote.pal.redText) + "'>· yesterday</font>" }
            ]
            Row {
              required property var modelData
              spacing: page.sp(9)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(sampleNote.size * 0.8); height: width
                radius: page.sp(3)
                color: parent.modelData.done ? sampleNote.pal.greenText : "transparent"
                border.width: parent.modelData.done ? 0 : Math.max(1, page.sp(1.5))
                border.color: sampleNote.pal.dim
              }
              Text {
                textFormat: Text.StyledText
                text: parent.modelData.words
                color: parent.modelData.done ? sampleNote.pal.dim : sampleWords.ink
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: sampleNote.size
              }
            }
          }
          Item { width: 1; height: page.sp(4) }
          // A private block: sunk paper, the lock's colour (docs/files.md, B · Paper).
          Rectangle {
            width: parent.width
            height: privateWords.implicitHeight + page.sp(16)
            radius: page.sp(6)
            color: sampleNote.pal.sunk
            Text {
              id: privateWords
              x: page.sp(12)
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - page.sp(24)
              textFormat: Text.StyledText
              wrapMode: Text.WordWrap
              text: "<font color='" + sampleWords.hex(sampleNote.pal.magentaText) + "'>private</font>  a thought the agent does not see"
              color: sampleNote.pal.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: sampleNote.size
            }
          }
          Text {
            topPadding: page.sp(8)
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: "a hint, in the faint grey"
            color: sampleNote.pal.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
        }
      }

      SettingsFoot {
        id: themeFoot
        page: themeSheet.page
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        keys: page.footKeys([["↑↓ try a theme", ""], [page.themeBoth && parent.roomy ? "Tab light / dark" : "", "themeFlip"],
                             ["Enter keeps it", ""], [page.keyName("themeMake") + " your own", "themeMake"],
                             ["Esc back to " + page.themeNameOf(page.themeKept), ""]])
      }
    }
  }
}
