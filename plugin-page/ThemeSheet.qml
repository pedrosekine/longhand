import Quickshell
import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Theme.js" as Theme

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
// Your own theme's colours are edited here too (2026-12-09; Page.qml,
// editTheme): the list turns into its colours, each named for what the
// page does with it, the picked one opening into three sliders and its
// hex, and the note beside drawn in them as they change.
BorderSurface {
  id: themeSheet
  required property Item page
  readonly property var content: page.contentItem
  property alias themeKeysRef: themeKeys
  property alias sampleRef: sampleNote
  property alias footRef: themeFoot
  property alias themeFieldRef: hexField
  property alias editPanelRef: editPanel
  // The colour open in the editor, whose row the sliders sit under.
  property Item openRow: null
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)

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

  // The picked colour's row, all of it (open, with its sliders), in sight.
  function showRow(row) {
    if (!row) return
    var top = row.y + editColumn.y, bottom = top + row.height
    if (top < themeFlick.contentY) themeFlick.contentY = Math.max(0, top)
    else if (bottom > themeFlick.contentY + themeFlick.height) themeFlick.contentY = Math.max(0, bottom - themeFlick.height + themeSheet.page.sp(4))
  }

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
        title: page.themeEditing ? "THEME · " + page.themeEditName.toUpperCase() : "THEME"
        onBack: page.themeEditing ? page.closeThemeEdit() : page.closeTheme()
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
        width: (parent.roomy ? page.sp(page.themeEditing ? 280 : 240) : parent.width) + page.sp(20)
        clip: true
        contentWidth: width
        contentHeight: page.themeEditing ? editColumn.implicitHeight + fileLink.height + page.sp(24)
          : themeColumn.implicitHeight + ownWords.implicitHeight + makeLink.height + page.sp(34)
        boundsBehavior: Flickable.StopAtBounds
        TouchScroll { flickable: themeFlick }

        Column {
          id: themeColumn
          visible: !page.themeEditing
          x: page.sp(10)
          width: themeFlick.width - page.sp(20)
          spacing: page.sp(2)

          // Not while a theme's colours are edited: hidden, each row still
          // asked its theme's colours again at every colour written, off
          // Omarchy from the disk (2026-12-09).
          Repeater {
            model: themeSheet.visible && !page.themeEditing ? page.themeList : []
            Item {
              id: themeRow
              required property var modelData
              required property int index
              readonly property bool picked: page.themeFocus === index
              readonly property bool kept: page.themeKept === modelData.id
              readonly property bool lit: picked && page.here === "center" && themeSheet.visible
              // Its colours in the system's mode now, for the row's marks.
              readonly property var sample: { page.systemDark; page.omarchyThemes; page.themeRev; return page.themeSample(modelData.id) }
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
              // not tried by itself. Resting, not passing (2026-12-09, the
              // review): the way down to "make your own" or across to light
              // and dark crossed rows, and the button then acted on the
              // last one crossed. A row is tried once the pointer has
              // stayed on it a moment (restTimer).
              HoverHandler {
                id: rowHover
                onHoveredChanged: {
                  if (hovered && page.handOn && !themeRow.picked) restTimer.restart()
                  else restTimer.stop()
                }
              }
              Timer {
                id: restTimer
                interval: 350
                onTriggered: if (rowHover.hovered && page.handOn && !themeRow.picked) page.tryTheme(themeRow.index)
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
        // F2 on your own: its new name typed here, over the link; Enter
        // keeps it, Esc as it was (2026-12-09, the review).
        TextField {
          id: renameField
          visible: page.themeRenaming && !page.themeEditing
          x: page.sp(10)
          y: themeColumn.implicitHeight + page.sp(10)
          width: themeColumn.width
          placeholderText: "a new name"
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
          foreground: page.foreground
          onVisibleChanged: if (visible) {
            text = page.themeAtFocus ? page.themeAtFocus.name : ""
            later.call(function () { renameField.forceActiveFocus(); renameField.selectAll() })
          }
          onActiveFocusChanged: if (!activeFocus && page.themeRenaming) page.themeRenaming = false
          Keys.priority: Keys.BeforeItem
          Keys.onPressed: function (event) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { page.themeRenameDone(renameField.text); event.accepted = true }
            else if (event.key === Qt.Key_Escape) { page.themeRenameDone(""); event.accepted = true }
          }
        }
        SettingLink {
          id: makeLink
          visible: !page.themeEditing && !page.themeRenaming
          x: page.sp(10)
          y: themeColumn.implicitHeight + page.sp(14)
          page: themeSheet.page
          readonly property var at: page.themeAtFocus
          readonly property bool mine: page.themeMine(at)
          // Named, so what it copies is seen before the click.
          text: mine ? "change its colours" : "make your own from " + (at ? page.themeNameOf(at.id) : "this one")
          tip: page.tip(mine ? "Its colours, each changed here and seen at once" : "A copy of its colours, yours to change here", "themeMake")
          onClicked: { page.makeTheme(); themeKeys.forceActiveFocus() }
        }
        Text {
          id: ownWords
          visible: !page.themeEditing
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

        // Your own theme's colours (2026-12-09): a row each, its swatch,
        // its name in the page's words and its hex; the picked one, open,
        // grows to hold the sliders (editPanel, below, laid over the room
        // its row makes).
        Column {
          id: editColumn
          visible: page.themeEditing
          x: page.sp(10)
          width: themeFlick.width - page.sp(20)
          spacing: page.sp(2)

          Repeater {
            model: themeSheet.visible && page.themeEditing ? page.themeEditRoles : []
            Item {
              id: editRow
              required property var modelData
              required property int index
              readonly property bool picked: page.themeEditRow === index
              readonly property bool open: picked && page.themeEditOpen
              readonly property bool lit: picked && page.here === "center" && themeSheet.visible
              readonly property string hex: { page.themeEditAll; page.themeEditDark; editPal.headings; return page.themeEditShown(modelData.key) }
              readonly property bool inFile: !!page.themeEditKeys[modelData.key]
              readonly property var editPal: page.themeEditPal
              width: parent.width
              height: rowHead.height + (open ? editPanel.height : 0)
              onOpenChanged: if (open) themeSheet.openRow = editRow
              Component.onCompleted: { if (open) themeSheet.openRow = editRow; if (lit) page.selected(rowHead, "center", true) }
              onLitChanged: page.selected(rowHead, "center", lit)
              onPickedChanged: if (picked) later.call(themeSheet.showRow, editRow)
              onHeightChanged: if (picked) later.call(themeSheet.showRow, editRow)

              Rectangle {
                anchors.fill: parent
                anchors.leftMargin: -page.sp(10)
                anchors.rightMargin: -page.sp(10)
                radius: Style.cornerRadius
                color: editRow.picked ? page.selectedFill : "transparent"
              }
              Item {
                id: rowHead
                width: parent.width
                height: roleName.implicitHeight + page.sp(14)
                Rectangle {
                  id: swatch
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  width: page.sp(16); height: width
                  radius: page.sp(4)
                  color: editRow.hex
                  border.width: 1
                  border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.25)
                }
                Text {
                  id: roleName
                  anchors.left: swatch.right
                  anchors.leftMargin: page.sp(10)
                  anchors.right: roleHex.left
                  anchors.rightMargin: page.sp(8)
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  text: editRow.modelData.name
                  color: page.foreground
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.body)
                }
                // Its hex; a colour the file has no key for is the page's
                // own, and says so in the faint grey.
                Text {
                  id: roleHex
                  anchors.right: parent.right
                  anchors.baseline: roleName.baseline
                  textFormat: Text.PlainText
                  text: editRow.inFile ? editRow.hex : "page's"
                  color: editRow.inFile ? page.dim : page.faint
                  font.family: page.codeFamily
                  font.pixelSize: page.fs(Style.font.caption)
                }
                MouseArea {
                  anchors.fill: parent
                  anchors.leftMargin: -page.sp(10)
                  anchors.rightMargin: -page.sp(10)
                  cursorShape: Qt.PointingHandCursor
                  onClicked: editRow.open ? page.themeEditCloseRow() : page.themeEditOpenRow(editRow.index)
                }
                Tip {
                  host: themeSheet.page
                  shown: rowHover.hovered && page.handOn
                  text: editRow.modelData.what
                }
                HoverHandler { id: rowHover }
              }
            }
          }
        }

        // The open colour: what it is for, its hue, saturation and
        // lightness as sliders (a drag, or ←→ on the one picked), its hex
        // to type or paste, and what the page makes of it.
        Column {
          id: editPanel
          readonly property var role: page.themeEditRoles[page.themeEditRow] || ({ key: "", what: "" })
          readonly property color now: { page.themeEditAll; page.themeEditDark; return page.themeEditShown(role.key) }
          // The hex box says the colour as it moves, unless it is being typed.
          onNowChanged: if (!hexField.activeFocus) hexField.text = page.themeHex(now)
          visible: page.themeEditing && page.themeEditOpen && themeSheet.openRow !== null
          x: page.sp(10) + page.sp(26)
          y: themeSheet.openRow ? editColumn.y + themeSheet.openRow.y + themeSheet.openRow.height - height : 0
          width: editColumn.width - page.sp(26)
          spacing: page.sp(4)
          bottomPadding: page.sp(12)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: editPanel.role.what
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Item { width: 1; height: page.sp(2) }
          Repeater {
            model: [{ part: 0, name: "Hue", most: 360, unit: "°" },
                    { part: 1, name: "Saturation", most: 100, unit: "%" },
                    { part: 2, name: "Lightness", most: 100, unit: "%" }]
            Item {
              id: slider
              required property var modelData
              readonly property bool lit: page.themeEditPart === modelData.part
              readonly property real value: page.themeEditHsl[modelData.part]
              width: parent.width
              height: page.sp(24)
              Rectangle {
                anchors.fill: parent
                anchors.leftMargin: -page.sp(6)
                anchors.rightMargin: -page.sp(6)
                radius: Style.cornerRadius
                color: slider.lit ? page.hoverFill : "transparent"
              }
              Text {
                id: sliderName
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: page.sp(70)
                textFormat: Text.PlainText
                text: slider.modelData.name
                color: slider.lit ? page.foreground : page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              Text {
                id: sliderValue
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: page.sp(36)
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
                text: Math.round(slider.value) + slider.modelData.unit
                color: slider.lit ? page.foreground : page.dim
                font.family: page.codeFamily
                font.pixelSize: page.fs(Style.font.caption)
              }
              Item {
                id: track
                anchors.left: sliderName.right
                anchors.right: sliderValue.left
                anchors.rightMargin: page.sp(10)
                anchors.verticalCenter: parent.verticalCenter
                height: page.sp(8)
                // The colour along the slider, the other two held.
                function at(t) {
                  var h = page.themeEditHsl, p = slider.modelData.part
                  return Theme.hexOf(p === 0 ? [t * 360, h[1], h[2]] : p === 1 ? [h[0], t * 100, h[2]] : [h[0], h[1], t * 100])
                }
                Rectangle {
                  anchors.fill: parent
                  radius: height / 2
                  border.width: 1
                  border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.2)
                  gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: track.at(0.0) }
                    GradientStop { position: 1 / 6; color: track.at(1 / 6) }
                    GradientStop { position: 2 / 6; color: track.at(2 / 6) }
                    GradientStop { position: 3 / 6; color: track.at(3 / 6) }
                    GradientStop { position: 4 / 6; color: track.at(4 / 6) }
                    GradientStop { position: 5 / 6; color: track.at(5 / 6) }
                    GradientStop { position: 1.0; color: track.at(1.0) }
                  }
                }
                Rectangle {
                  width: page.sp(14); height: width; radius: width / 2
                  anchors.verticalCenter: parent.verticalCenter
                  x: Math.round(slider.value / slider.modelData.most * track.width - width / 2)
                  color: editPanel.now
                  border.width: Math.max(2, page.sp(2))
                  border.color: slider.lit ? page.foreground : page.dim
                }
                MouseArea {
                  anchors.fill: parent
                  anchors.margins: -page.sp(8)
                  cursorShape: Qt.PointingHandCursor
                  function take(x) {
                    var t = Math.max(0, Math.min(1, (x - page.sp(8)) / track.width))
                    page.themeEditSetPart(slider.modelData.part, t * slider.modelData.most)
                  }
                  onPressed: function (mouse) {
                    page.themeEditFresh = true
                    page.themeEditToPart(slider.modelData.part)
                    take(mouse.x)
                  }
                  onPositionChanged: function (mouse) { if (pressed) take(mouse.x) }
                }
              }
            }
          }
          Row {
            spacing: page.sp(10)
            TextField {
              id: hexField
              FieldMenu { page: themeSheet.page; field: parent }
              width: page.sp(110)
              placeholderText: "#a1b2c3"
              font.family: page.codeFamily
              font.pixelSize: page.fs(Style.font.bodySmall)
              foreground: page.foreground
              Keys.priority: Keys.BeforeItem
              Keys.onPressed: function (event) { if (page.themeEditFieldKey(event, hexField.text)) event.accepted = true }
              onTextEdited: page.themeEditTyped(text)
              onActiveFocusChanged: if (activeFocus && page.themeEditPart !== 3) page.themeEditPart = 3
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: page.themeEditPart === 3 ? "Enter takes it" : page.keyName("themeEditHex") + " types it"
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
          }
          Text {
            width: parent.width
            topPadding: page.sp(2)
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: { page.themeEditAll; page.themeEditDark; return page.themeEditSays(editPanel.role.key) }
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
        }

        SettingLink {
          id: fileLink
          visible: page.themeEditing
          x: page.sp(10)
          y: editColumn.implicitHeight + page.sp(14)
          page: themeSheet.page
          text: "open its file"
          tip: page.tip("The theme's file, in your editor: the same colours, by hand", "themeEditFile")
          onClicked: { page.themeEditOpenFile(); themeKeys.forceActiveFocus() }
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
        readonly property var pal: page.themeEditing ? page.themeEditPal : page.themeSampleFlipped ? otherPal : page.themePal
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
              readonly property bool lit: !page.themeBoth || (modelData === "dark") === (page.themeEditing ? page.themeEditDark : page.themeSampleDark)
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
                onClicked: { if (page.themeEditing) page.themeEditFlip(); else page.themeFlip = !page.themeFlip; themeKeys.forceActiveFocus() }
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
          // A search's matches and a selection, washed over the paper as a
          // note draws them (Page.qml: yellow at 30%, orange at 55%, the
          // selection as it is): every colour the editor lists is seen here.
          Text {
            id: sampleMarks
            readonly property var p: sampleNote.pal
            function over(c, a) { return String(p.mix(p.background, Qt.rgba(c.r, c.g, c.b, 1), a * c.a)) }
            width: parent.width
            topPadding: page.sp(2)
            textFormat: Text.RichText
            wrapMode: Text.WordWrap
            text: "Found <span style='background-color:" + over(p.yellow, 0.3) + "'>&nbsp;rain&nbsp;</span> twice, "
              + "<span style='background-color:" + over(p.orange, 0.55) + "'>&nbsp;rain&nbsp;</span> the one you are on; "
              + "<span style='background-color:" + over(p.selection, 1) + "'>a few words selected</span>"
            color: sampleWords.ink
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: sampleNote.size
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
        keys: page.themeEditing && page.themeEditOpen
          ? page.footKeys([["↑↓ hue, saturation, lightness, hex", ""], ["←→ move it (Shift: by 10)", ""],
                           [page.keyName("themeEditHex") + " type it", "themeEditHex"], [page.keyName("themeEditUndo") + " undo", "themeEditUndo"],
                           ["Enter or Esc done", ""]])
          : page.themeEditing
          ? page.footKeys([["↑↓ pick a colour", ""], ["Enter change it", ""],
                           [page.themeEditBoth ? "Tab light / dark" : "", "themeFlip"],
                           [page.themeEditRow === 0 ? "" : page.keyName("themeEditClear") + " the page's own", "themeEditClear"],
                           [page.keyName("themeEditUndo") + " undo", "themeEditUndo"],
                           ["Esc back to the themes", ""]])
          : page.themeDeleting
          ? "delete " + (page.themeAtFocus ? page.themeAtFocus.name : "it") + "? Enter deletes it (its folder goes to themes-deleted) · Esc keeps it"
          : page.themeRenaming ? "Enter keeps the name · Esc as it was"
          : page.footKeys([["↑↓ try a theme", ""], [page.themeBoth && parent.roomy ? "Tab light / dark" : "", "themeFlip"],
                             ["Enter keeps it", ""], [page.keyName("themeMake") + " your own", "themeMake"],
                             [page.themeMine(page.themeAtFocus) ? page.keyName("themeRename") + " rename" : "", "themeRename"],
                             [page.themeMine(page.themeAtFocus) ? page.keyName("themeDelete") + " delete" : "", "themeDelete"],
                             ["Esc back to " + page.themeNameOf(page.themeKept), ""]])
      }
    }
  }
}
