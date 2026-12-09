import Quickshell
import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Ui
import "Shortcuts.js" as Sc

// Settings (Ctrl+, or the gear at the sidebar's foot). Moved out of
// Page.qml on 2026-10-18; `page` is the page itself.
//
// A page of its own since 2026-11-30 (the settings page): the whole window
// (the sidebar steps aside while it is open), a rail on the left with a
// find box and the sections, the section's settings on the right, each a
// row of its name, a line on it and its control. A sheet of its own (the
// model's, what the agent knows, may do and search, the check-in) is drawn
// in the detail's place (panelX…), the rail beside it, so another section
// is one click away from anywhere in Settings. In a narrow window the rail
// goes over the detail, its sections side by side.
BorderSurface {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: settingsSheet
  required property Item page
  readonly property var content: page.contentItem
  readonly property var pal: page.palette
  property alias settingsFieldRef: settingsField
  property alias settingsKeysRef: settingsKeys
  property alias findFieldRef: findField
  property alias authorFieldRef: authorField
  property alias languagesFieldRef: languagesField
  readonly property var fontFieldRef: page.fontPicking === "codeFont" ? codePick.field : fontPick.field

  // Where the detail is, in the page's own coordinates: the sheets of
  // their own are drawn there.
  readonly property real panelX: settingsSheet.x + settingsSheet.contentLeftInset + frame.x + panel.x
  readonly property real panelY: settingsSheet.y + settingsSheet.contentTopInset + frame.y + panel.y
  readonly property real panelWidth: panel.width
  readonly property real panelHeight: panel.height

  // The keys go to the find box while finding, to the field of a row that
  // types once Enter (or a click) went into it, else to the list: a row
  // with a box is walked past like any other (page.settingsTyping).
  function activeInput() {
    if (page.settingsFinding) return findField
    var k = page.settingsPicked()
    if (page.settingsFieldKind === "rename" || (k === "field" && page.settingsTyping)) return settingsField
    if (page.fontPicking !== "") return settingsSheet.fontFieldRef
    if (k === "exportAuthor" && page.settingsTyping) return authorField
    if (k === "languages" && page.settingsTyping) return languagesField
    return settingsKeys
  }
  function focusActive() {
    if (!settingsSheet.visible || page.settingsView !== "main" || page.whatsNewOpen || page.keysOpen) return
    settingsSheet.activeInput().forceActiveFocus()
  }
  function syncFocus() {
    if (!settingsSheet.visible || page.settingsView !== "main") return
    var mine = [settingsKeys, settingsField, findField, authorField, languagesField, fontPick.field, codePick.field]
    if (!mine.some(function (it) { return it.activeFocus })) return     // the keys are elsewhere: left there
    var want = settingsSheet.activeInput()
    if (!want.activeFocus) want.forceActiveFocus()
  }
  // The field, scrolled to: a rename of the first calendar opened a box
  // below the fold.
  function showField() { later.call(function () { settingsSheet.ensureVisible(fieldRow) }) }
  function ensureVisible(item) {
    if (!item || !settingsFlick || !item.visible) return
    var p = item.mapToItem(settingsBody, 0, 0)
    var top = p.y
    var bot = p.y + item.height
    if (top < settingsFlick.contentY) settingsFlick.contentY = Math.max(0, top - page.sp(8))
    else if (bot > settingsFlick.contentY + settingsFlick.height) settingsFlick.contentY = Math.max(0, bot - settingsFlick.height + page.sp(8))
  }
  function rowFocused(it) { later.call(function () { settingsSheet.ensureVisible(it) }) }
  Connections {
    target: page
    function onSettingsFocusChanged() { settingsSheet.syncFocus() }
    function onSettingsFieldKindChanged() { settingsSheet.syncFocus() }
    function onSettingsFindingChanged() { settingsSheet.syncFocus() }
    function onFontPickingChanged() { settingsSheet.syncFocus() }
    function onSettingsTypingChanged() { settingsSheet.syncFocus() }
    // Another section: from its top.
    function onSettingsSectionChanged() { settingsFlick.contentY = 0 }
  }

  Item {
    id: settingsKeys
    focus: true
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function (event) { if (page.settingsKey(event)) event.accepted = true }
  }

  // Not under the keys sheet: it is drawn in Settings' place, as over the
  // dashboard, and Settings is there again after it.
  visible: page.centerView === "settings"
  x: page.wideX
  y: page.alongside ? 0 : page.sheetMargin
  width: page.wideWidth
  height: page.alongside ? content.height : content.height - page.sheetMargin * 2
  radius: page.alongside ? 0 : page.overlayRadius
  color: page.background
  borderSpec: page.cardSpec
  padding: page.sheetPadding

  MouseArea { anchors.fill: parent; onClicked: settingsSheet.focusActive() }

  // A section's heading, and what it is for.
  component SectionHead: Column {
    id: head
    required property Item page
    property string sec: ""
    readonly property bool finding: page.settingsFilter.trim() !== ""
    readonly property var info: page.settingsSections.filter(function (s) { return s.id === head.sec })[0] || ({})
    width: parent ? parent.width : 0
    visible: finding ? page.settingsSectionHits(sec) > 0 : page.settingsSection === sec
    spacing: page.sp(6)
    topPadding: finding ? page.sp(16) : 0
    bottomPadding: page.sp(12)
    Text {
      textFormat: Text.PlainText
      text: head.finding ? String(head.info.title || "").toUpperCase() : (head.info.title || "")
      color: head.finding ? head.page.dim : head.page.foreground
      font.family: head.page.fontFamily
      font.styleName: head.page.fontStyle
      font.pixelSize: head.page.fs(head.finding ? Style.font.caption : Style.font.heading)
      font.weight: head.finding ? Font.Normal : Font.DemiBold
    }
    Text {
      visible: !head.finding
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: head.info.about || ""
      color: head.page.faint
      font.family: head.page.fontFamily
      font.styleName: head.page.fontStyle
      font.pixelSize: head.page.fs(Style.font.bodySmall)
    }
  }

  Item {
    id: inner
    anchors.fill: parent
    anchors.topMargin: settingsSheet.contentTopInset
    anchors.rightMargin: settingsSheet.contentRightInset
    anchors.bottomMargin: settingsSheet.contentBottomInset
    anchors.leftMargin: settingsSheet.contentLeftInset

    readonly property int railWidth: page.sp(196)
    readonly property int gap: page.sp(44)
    readonly property int detailMax: Math.round(page.measure * 1.3)
    readonly property bool narrow: width < railWidth + gap + page.sp(400)

    Item {
      id: frame
      width: inner.narrow ? inner.width : Math.min(inner.width, inner.railWidth + inner.gap + inner.detailMax)
      x: Math.round((inner.width - width) / 2)
      height: inner.height

      // ---- the rail: the title, the find box, the sections
      Column {
        id: rail
        width: inner.narrow ? frame.width : inner.railWidth
        spacing: page.sp(14)

        Item {
          width: parent.width
          height: Math.max(railTitle.implicitHeight, backWord.implicitHeight)
          Text {
            id: railTitle
            textFormat: Text.PlainText
            text: "SETTINGS"
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Text {
            id: backWord
            anchors.right: parent.right
            textFormat: Text.PlainText
            text: "‹ back"
            color: backArea.containsMouse && page.handOn ? page.accent : page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
            MouseArea {
              id: backArea
              anchors.fill: parent
              anchors.margins: -page.sp(4)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: page.toggleSettings()
              Tip { host: page; shown: parent.containsMouse; text: "Close Settings   Esc" }
            }
          }
        }

        TextField {
          FieldMenu { page: settingsSheet.page; field: parent }
          id: findField
          width: parent.width
          placeholderText: "find a setting   " + page.keyName("settingsFind")
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
          foreground: page.foreground
          onActiveFocusChanged: if (activeFocus && !page.settingsFinding) { page.settingsToMain(); page.settingsFinding = true }
          onTextChanged: page.settingsFilter = text
          Keys.priority: Keys.BeforeItem
          Keys.onPressed: function (event) { if (page.settingsFindKey(event)) event.accepted = true }
        }

        Flow {
          id: sectionFlow
          width: parent.width
          spacing: inner.narrow ? page.sp(6) : page.sp(2)
          Repeater {
            model: page.settingsSections
            Rectangle {
              id: sec
              required property var modelData
              readonly property bool on: page.settingsFilter.trim() === "" && page.settingsSection === modelData.id
              readonly property int hits: page.settingsFilter.trim() === "" ? -1 : page.settingsSectionHits(modelData.id)
              width: inner.narrow ? secWord.implicitWidth + page.sp(22) : sectionFlow.width
              height: secWord.implicitHeight + page.sp(14)
              radius: Style.cornerRadius
              color: on ? page.selectedFill : secArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
              opacity: hits === 0 ? 0.45 : 1
              Text {
                id: secWord
                x: page.sp(11)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: sec.modelData.title
                color: sec.on ? page.foreground : secArea.containsMouse && page.handOn ? page.accent : page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.body)
              }
              // What is in it at a glance: how many calendars, found rows.
              Text {
                visible: !inner.narrow && text !== ""
                anchors.right: parent.right
                anchors.rightMargin: page.sp(11)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: sec.hits > 0 ? String(sec.hits)
                  : sec.hits < 0 && sec.modelData.id === "calendars" && page.calendarCount > 0 ? String(page.calendarCount)
                  : sec.hits < 0 && sec.modelData.id === "agent" && !page.noteService.agentModel ? "off" : ""
                color: page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.caption)
              }
              MouseArea {
                id: secArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.settingsGo(sec.modelData.id)
                Tip { host: page; shown: parent.containsMouse; text: sec.modelData.about }
              }
            }
          }
        }
      }

      // ---- the detail: the section's rows, or what the find box found
      Item {
        id: panel
        x: inner.narrow ? 0 : inner.railWidth + inner.gap
        y: inner.narrow ? rail.height + page.sp(22) : 0
        width: frame.width - x
        height: frame.height - y
        visible: page.settingsView === "main"

        Flickable {
          id: settingsFlick
          acceptedButtons: Qt.NoButton
          QC.ScrollBar.vertical: ScrollMark { page: settingsSheet.page }
          anchors.top: parent.top
          anchors.bottom: settingsNoteLine.visible ? settingsNoteLine.top : settingsFoot.top
          anchors.bottomMargin: page.sp(12)
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.leftMargin: -page.sp(12)
          anchors.rightMargin: -page.sp(12)
          clip: true
          contentWidth: width
          contentHeight: settingsBody.implicitHeight + page.sp(8)
          boundsBehavior: Flickable.StopAtBounds
          TouchScroll { flickable: settingsFlick }

          Column {
            id: settingsBody
            x: page.sp(12)
            width: settingsFlick.width - page.sp(24)
            spacing: page.sp(2)

            Text {
              visible: page.settingsFilter.trim() !== "" && page.settingsFirst("") < 0
              width: parent.width
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: "Nothing in Settings goes by “" + page.settingsFilter.trim() + "”. Esc empties the box."
              color: page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.body)
            }

            // ================= General
            SectionHead { page: settingsSheet.page; sec: "general" }

            SettingRow {
              page: settingsSheet.page
              kind: "sound"
              hint: "A short, soft sound when you tick something. Never when you untick, never for what Longhand changes itself, "
                + "never while notifications are silenced."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "hear it"
                tip: "The tick, played once (even when it is off)"
                onClicked: { page.settingsFocus = page.settingsAt("sound"); page.playTick(true); settingsSheet.focusActive() }
              }
              SettingSwitch {
                page: settingsSheet.page
                on: page.settingsData.tickSound !== false
                tip: page.tip("The tick's sound: on or off", "settingsChange")
                onToggled: { page.settingsFocus = page.settingsAt("sound"); page.toggleTickSound(); settingsSheet.focusActive() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "pointer"
              hint: "The mouse pointer goes where the keys go" + ((page.onWindows || page.onMac || page.onLinuxDesktop) ? "" : ", as Hyprland's goes to the window")
                + ": into the pane that has them, onto the row picked, beside the cursor. Never while your hand is on the mouse."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingChoice {
                page: settingsSheet.page
                options: [{ value: "panes", text: "pane changes" }, { value: "every", text: "every row" }, { value: "off", text: "off" }]
                current: page.pointerMode
                tip: page.tip("The pointer (←→ on its row)", "settingsChange")
                onPicked: function (v) { page.settingsFocus = page.settingsAt("pointer"); page.setPointer(v); settingsSheet.focusActive() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "weekStart"
              hint: "The calendar's first column, in the sidebar and the dashboard."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingChoice {
                page: settingsSheet.page
                options: [{ value: "monday", text: "Monday" }, { value: "sunday", text: "Sunday" }, { value: "saturday", text: "Saturday" }]
                current: page.weekStartName
                tip: "The week's first day (←→ on its row)"
                onPicked: function (v) { page.settingsFocus = page.settingsAt("weekStart"); page.setWeekStart(v); settingsSheet.focusActive() }
              }
            }

            // ================= Appearance
            SectionHead { page: settingsSheet.page; sec: "appearance" }

            // The theme (2026-11-29; themes/README.md): its list one key
            // away (ThemeSheet.qml), each theme shown as it is reached. On
            // Omarchy since 2026-12-05 too: follow Omarchy's (the default),
            // or keep any of its themes, or your own, for Longhand alone.
            SettingRow {
              page: settingsSheet.page
              kind: "theme"
              hint: page.themesOmarchy ? "The page's colours. " + page.sayModes(page.themeList[page.themeAt(page.themeKept)]) + "."
                : page.themeFile !== "" ? "Drawn in the colors.toml at " + page.themeFile + ", which wins over the theme picked here."
                : "The page's colours, its popups' and Longhand's icons. " + page.sayModes(page.themeList[page.themeAt(page.themeKept)])
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: page.themeNameOf(page.themeKept)
                color: page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.body)
              }
              SettingLink {
                page: settingsSheet.page
                text: "change"
                tip: page.tip("The themes, each shown as you reach it", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("theme"); page.openTheme() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "zoom"
              hint: "The whole page, text and spacing, as " + page.keyName("zoomIn") + " and " + page.keyName("zoomOut") + " do anywhere."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "−"
                tip: "Smaller   ←"
                onClicked: { page.settingsFocus = page.settingsAt("zoom"); page.zoomBy(-1); settingsSheet.focusActive() }
              }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                width: page.sp(48)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: Math.round(page.zoom * 100) + "%"
                color: page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
              SettingLink {
                page: settingsSheet.page
                text: "+"
                tip: "Larger   →"
                onClicked: { page.settingsFocus = page.settingsAt("zoom"); page.zoomBy(1); settingsSheet.focusActive() }
              }
              SettingLink {
                visible: page.zoom !== 1
                page: settingsSheet.page
                text: "100%"
                tip: page.tip("Back to 100%", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("zoom"); page.setZoom(1); settingsSheet.focusActive() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "font"
              hint: "The face your notes are written in."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: page.fontShown
                color: page.foreground
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.body)
              }
              SettingLink {
                page: settingsSheet.page
                text: "choose"
                tip: page.tip("Another face, from those installed", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("font"); page.openFontPick("font") }
              }
              below: FontPick { id: fontPick; page: settingsSheet.page; kind: "font" }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "codeFont"
              hint: "For fenced code and a note's frontmatter."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: page.codeFontShown
                color: page.foreground
                font.family: page.codeFamily
                font.pixelSize: page.fs(Style.font.body)
              }
              SettingLink {
                page: settingsSheet.page
                text: "choose"
                tip: page.tip("Another face, from those installed", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("codeFont"); page.openFontPick("codeFont") }
              }
              below: FontPick { id: codePick; page: settingsSheet.page; kind: "codeFont" }
            }

            // ================= Notes
            SectionHead { page: settingsSheet.page; sec: "notes" }

            // Where the notes are (2026-11-29): the first run's answer, seen
            // and changed here, so a wrong folder on day one is not for good.
            SettingRow {
              page: settingsSheet.page
              kind: "notes"
              hint: page.sayNotes()
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "open"
                tip: page.tip("The folder, in the file manager", "settingsOpenFolder")
                onClicked: { page.settingsFocus = page.settingsAt("notes"); page.openNotesFolder() }
              }
              SettingLink {
                page: settingsSheet.page
                text: "another folder"
                tip: page.tip("Keep each day's note in another folder", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("notes"); page.openNotes() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "inbox"
              hint: "The agent offers to file each new paper that lands in a folder (Downloads, say) into your notes. "
                + (page.settingsData.autonomy && page.settingsData.autonomy.file === "never"
                   ? "Filing is set to never in what it may do." : "It asks first unless what it may do says otherwise.")
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingSwitch {
                page: settingsSheet.page
                on: page.inboxFolder !== ""
                tip: page.tip("Papers filed from a folder: on or off", "settingsChange")
                onToggled: { page.settingsFocus = page.settingsAt("inbox"); page.toggleInbox(); settingsSheet.focusActive() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "inboxDir"
              hint: page.homeShort(page.inboxFolder.replace(/^~/, Quickshell.env("HOME") || "~"))
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "open"
                tip: page.tip("The folder, in the file manager", "settingsOpenFolder")
                onClicked: { page.settingsFocus = page.settingsAt("inboxDir"); page.openFolder(page.inboxFolder) }
              }
              SettingLink {
                page: settingsSheet.page
                text: "another folder"
                tip: page.tip("Choose the folder papers are filed from", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("inboxDir"); page.pickFolder("inboxDir") }
              }
            }

            // Zotero, read where it is (2026-12-06): its state, and which
            // collection feeds which project's Shelf.
            SettingRow {
              page: settingsSheet.page
              kind: "zotero"
              hint: page.sayZotero()
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "look again"
                tip: page.tip("Ask Zotero again", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("zotero"); page.readZotero() }
              }
            }

            // Your reading written into Zotero (2026-12-09, agent/zoteronotes.py).
            SettingRow {
              page: settingsSheet.page
              kind: "zoteroWrite"
              hint: "Each Zotero paper you mark gets one note in Zotero with your highlights, questions and comments, "
                + "kept up to date, and your project tags (#tag, Zotero's automatic tags). Nothing of yours there is changed."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingSwitch {
                page: settingsSheet.page
                on: page.zoteroWriteOn
                tip: page.tip("Your reading written into Zotero: on or off", "settingsChange")
                onToggled: { page.settingsFocus = page.settingsAt("zoteroWrite"); page.toggleZoteroWrite(); settingsSheet.focusActive() }
              }
            }

            SettingRow {
              id: authorRow
              page: settingsSheet.page
              kind: "exportAuthor"
              hint: "Under the title of every PDF you export."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              TextField {
                FieldMenu { page: settingsSheet.page; field: parent }
                id: authorField
                width: authorRow.under ? authorRow.width : page.sp(230)
                placeholderText: "no name"
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
                foreground: page.foreground
                // A click in it: its row, and typing in it.
                onActiveFocusChanged: if (activeFocus && !page.settingsTyping) { page.settingsFinding = false; page.settingsFocus = page.settingsAt("exportAuthor"); page.settingsTyping = true }
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: function (event) { if (page.settingsKey(event)) event.accepted = true }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "exportLook"
              hint: "Plain, black on white; or in your theme's colours."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingChoice {
                page: settingsSheet.page
                options: [{ value: "minimal", text: "plain" }, { value: "omarchy", text: "your theme" }]
                current: page.exportOpt("look", "minimal")
                tip: "How an export looks (←→ on its row; the export can change it each time)"
                onPicked: function (v) { page.settingsFocus = page.settingsAt("exportLook"); page.setExportOpt("look", v); settingsSheet.focusActive() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "exportDir"
              hint: page.homeShort(page.exportOpt("dir", "~/Downloads").replace(/^~/, Quickshell.env("HOME") || "~"))
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "open"
                tip: page.tip("The folder, in the file manager", "settingsOpenFolder")
                onClicked: { page.settingsFocus = page.settingsAt("exportDir"); page.openFolder(page.exportOpt("dir", "~/Downloads")) }
              }
              SettingLink {
                page: settingsSheet.page
                text: "another folder"
                tip: page.tip("Choose where exported PDFs are written", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("exportDir"); page.pickFolder("exportDir") }
              }
            }

            // ================= Calendars
            SectionHead { page: settingsSheet.page; sec: "calendars" }

            Text {
              visible: page.settingsSection === "calendars" && page.settingsFilter.trim() === "" && !!page.settingsState && !page.settingsState.configured
              width: parent.width
              bottomPadding: page.sp(6)
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: visible ? page.settingsLines()[0].text : ""
              color: page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }

            // One block per calendar: its name and where it goes, whether it
            // works, what the agent sees of it, and what can be done to it.
            Repeater {
              model: page.settingsState && page.settingsState.configured ? page.settingsState.calendars : []
              Item {
                id: calRow
                required property var modelData
                required property int index
                readonly property bool picked: page.settingsFocus === index
                readonly property bool lit: picked && visible && page.here === "center" && settingsSheet.visible && page.settingsView === "main"
                onPickedChanged: if (picked) settingsSheet.rowFocused(calRow)
                onLitChanged: page.selected(calRow, "center", lit)
                Component.onCompleted: if (lit) page.selected(calRow, "center", true)
                visible: page.settingsShown("calendar", index)
                width: parent.width
                height: visible ? calCol.implicitHeight + page.sp(18) : 0

                Rectangle {
                  anchors.fill: parent
                  anchors.leftMargin: -page.sp(12)
                  anchors.rightMargin: -page.sp(12)
                  radius: Style.cornerRadius
                  color: calRow.picked ? page.selectedFill : calHover.hovered && page.handOn ? page.hoverFill : "transparent"
                }
                HoverHandler { id: calHover; enabled: !calRow.picked }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: calRow.picked ? Qt.ArrowCursor : Qt.PointingHandCursor
                  onClicked: { page.settingsFinding = false; page.settingsFocus = calRow.index; settingsSheet.focusActive() }
                }

                Column {
                  id: calCol
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: page.sp(4)

                  // A Flow, so a long address goes under the name in a narrow
                  // window instead of past the edge.
                  Flow {
                    width: parent.width
                    spacing: page.sp(10)
                    Text {
                      id: calName
                      textFormat: Text.PlainText
                      text: calRow.modelData.name
                      color: page.foreground
                      font.family: page.fontFamily
                      font.styleName: page.fontStyle
                      font.pixelSize: page.fs(Style.font.body)
                    }
                    Text {
                      // Not when the name is the address already (a calendar
                      // not yet renamed is named for its host).
                      visible: calRow.modelData.address !== calRow.modelData.name + "/…"
                      topPadding: Math.max(0, calName.baselineOffset - addrMetrics.ascent)   // on the name's baseline
                      FontMetrics { id: addrMetrics; font: parent.font }
                      width: Math.min(implicitWidth, parent.width)
                      elide: Text.ElideMiddle
                      textFormat: Text.PlainText
                      text: calRow.modelData.address
                      color: page.faint
                      font.family: page.fontFamily
                      font.styleName: page.fontStyle
                      font.pixelSize: page.fs(Style.font.bodySmall)
                    }
                  }

                  Text {
                    readonly property var st: page.calendarStatus(calRow.modelData)
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: st.text
                    color: st.tone === "urgent" ? page.urgent : page.dim
                    font.family: page.fontFamily
                    font.styleName: page.fontStyle
                    font.pixelSize: page.fs(Style.font.bodySmall)
                  }

                  // What the agent sees of it.
                  Text {
                    textFormat: Text.PlainText
                    text: page.sayShare(calRow.modelData)
                    color: calRow.modelData.agent === "all" ? page.foreground : page.dim
                    font.family: page.fontFamily
                    font.styleName: page.fontStyle
                    font.pixelSize: page.fs(Style.font.bodySmall)
                  }

                  Item { width: 1; height: page.sp(4) }

                  // Its verbs; while Del asks, the question and its answers.
                  Flow {
                    readonly property bool asking: page.settingsAsking === calRow.index
                    width: parent.width
                    spacing: page.sp(8)
                    Text {
                      visible: parent.asking
                      topPadding: page.sp(4)
                      bottomPadding: page.sp(4)
                      textFormat: Text.PlainText
                      text: "Remove this calendar? Enter / Esc"
                      color: page.urgent
                      font.family: page.fontFamily
                      font.styleName: page.fontStyle
                      font.pixelSize: page.fs(Style.font.bodySmall)
                    }
                    Repeater {
                      model: parent.asking ? [{ text: "remove it", act: "yes" }, { text: "keep it", act: "no" }]
                        : [{ text: calRow.modelData.agent === "all" ? "classes only" : "share everything", act: "settingsShare" },
                           { text: "fetch now", act: "settingsFetch" }, { text: "rename", act: "settingsRename" },
                           { text: "remove", act: "settingsForget" }]
                      SettingLink {
                        required property var modelData
                        page: settingsSheet.page
                        text: modelData.text
                        tip: modelData.act !== "yes" && modelData.act !== "no" ? page.tip(modelData.text, modelData.act) : ""
                        onClicked: {
                          page.settingsFocus = calRow.index
                          if (modelData.act === "settingsShare") page.toggleShare(calRow.index)
                          else if (modelData.act === "settingsFetch") page.fetchCalendar(calRow.index)
                          else if (modelData.act === "settingsRename") page.startRename(calRow.index)
                          else if (modelData.act === "yes") { page.settingsAsking = -1; page.removeCalendar(calRow.index) }
                          else if (modelData.act === "no") page.settingsAsking = -1
                          else page.askRemoveCalendar(calRow.index)
                          settingsSheet.focusActive()
                        }
                      }
                    }
                  }
                }
              }
            }

            SettingRow {
              id: fieldRow
              page: settingsSheet.page
              kind: "field"
              label: page.settingsFieldKind === "rename" ? "Rename “" + page.renamingName + "”" : "Add a calendar"
              hint: page.settingsFieldKind === "rename" ? "" : "Paste its address (https://… or webcal://…) and press Enter: it is fetched at once."
              stacked: true
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              TextField {
                FieldMenu { page: settingsSheet.page; field: parent }
                id: settingsField
                width: fieldRow.width
                // Clicking or typing into the field picks its row so Enter adds it.
                onActiveFocusChanged: if (activeFocus && page.settingsFieldKind === "add" && !page.settingsTyping) { page.settingsFinding = false; page.settingsFocus = page.settingsAt("field"); page.settingsTyping = true }
                onTextChanged: {
                  if (page.settingsRestoring) return
                  if (page.settingsFieldKind === "add" && page.settingsNote !== "") page.settingsNote = ""   // typed again: the last word on it is old
                  if (text !== "" && page.settingsFieldKind === "add" && page.settingsPicked() !== "field") { page.settingsFocus = page.settingsAt("field"); page.settingsTyping = true }
                }
                placeholderText: page.settingsFieldKind === "rename" ? "its name"
                  : page.settingsState && page.settingsState.configured
                    ? "paste another calendar's address to add it" : "https://…  or  webcal://…"
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.body)
                foreground: page.foreground
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: function (event) { if (page.settingsKey(event)) event.accepted = true }
              }
            }

            Item { width: 1; height: page.sp(6); visible: page.settingsSection === "calendars" && page.settingsFilter.trim() === "" }

            Repeater {
              model: page.settingsSection === "calendars" && page.settingsFilter.trim() === "" ? page.courseLines() : []
              Text {
                required property var modelData
                width: parent.width
                topPadding: page.sp(2)
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: modelData.text
                color: modelData.tone === "faint" ? page.faint : page.dim
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
            }

            // ================= The agent
            SectionHead { page: settingsSheet.page; sec: "agent" }

            // Which model answers, or none (2026-11-29): the first run's
            // question again, so its "not now" is never for good.
            SettingRow {
              page: settingsSheet.page
              kind: "model"
              hint: page.sayModel()
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: page.modelChosen ? "change" : "choose one"
                tip: page.tip("Which model answers in the margin, or none", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("model"); page.openModel() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "effort"
              hint: "How long it thinks before it answers: more is slower, and spends more of your plan."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingChoice {
                page: settingsSheet.page
                options: page.modelEfforts.map(function (e) { return { value: e, text: e } })
                current: page.effortNow
                tip: "The model's effort (←→ on its row)"
                onPicked: function (v) { page.settingsFocus = page.settingsAt("effort"); page.setConfigKey("variant", v); settingsSheet.focusActive() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "fallback"
              hint: "Answers when the model cannot (a usage limit, a sign-in gone). " + page.sayFallback() + "."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: page.fallbackNow === "" ? "choose one" : "change"
                tip: page.tip("The model that answers when the first cannot", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("fallback"); page.openFallback() }
              }
            }

            // What it knows: a count here, the notebook itself one key away.
            SettingRow {
              page: settingsSheet.page
              kind: "notebook"
              hint: page.sayNotebook()
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "open"
                tip: page.tip("What the agent knows: its notes, to correct or forget", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("notebook"); page.openNotebook() }
              }
            }
            SettingRow {
              page: settingsSheet.page
              kind: "autonomy"
              hint: page.sayAutonomy()
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "open"
                tip: page.tip("What it may do: each kind of action, ask me · do it and tell me · never", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("autonomy"); page.openAutonomy() }
              }
            }
            SettingRow {
              page: settingsSheet.page
              kind: "search"
              hint: page.saySearchFolders()
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "open"
                tip: page.tip("What it may search: each folder of the vault, and how far back", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("search"); page.openSearchFolders() }
              }
            }
            // How it feels, once a week (2026-11-18).
            SettingRow {
              page: settingsSheet.page
              kind: "checkin"
              hint: page.sayCheckin()
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "open"
                tip: page.tip("How Longhand feels: eight answers, once a week, and the weeks so far", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("checkin"); page.openCheckin(false) }
              }
            }
            // The week's review, a row ↑↓ reach, once there is one.
            SettingRow {
              page: settingsSheet.page
              kind: "review"
              hint: page.hasReview ? page.fileName(page.agentChecks.latest_review) : ""
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "read"
                tip: page.tip("The agent's latest weekly review, read here", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("review"); page.openReview() }
              }
            }

            // ================= Keys
            SectionHead { page: settingsSheet.page; sec: "keys" }

            // The keys sheet stays one list for both (2026-11-30): read as a
            // cheat sheet from anywhere with its own key, and each key moved
            // from the same list, here or there.
            SettingRow {
              page: settingsSheet.page
              kind: "keys"
              hint: {
                page.keysVersion
                var n = Sc.countChanged(page.hyprKeys)
                return "Every key, found by what it does; Enter on one moves it. " + page.keyName("keys") + " shows the same list anywhere, "
                  + "opened where you are." + (n > 0 ? " " + n + (n === 1 ? " key moved" : " keys moved") + " so far." : "")
              }
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "see and change"
                tip: page.tip("Every key, and moving one", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("keys"); page.toggleKeys() }
              }
            }

            // ================= Updates
            SectionHead { page: settingsSheet.page; sec: "updates" }
            SettingsUpdates { page: settingsSheet.page; sheet: settingsSheet }

            // ================= Advanced
            SectionHead { page: settingsSheet.page; sec: "advanced" }

            SettingRow {
              id: languagesRow
              page: settingsSheet.page
              kind: "languages"
              hint: "Told apart in your notes, for the agent and the week's numbers. Commas between."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              TextField {
                FieldMenu { page: settingsSheet.page; field: parent }
                id: languagesField
                width: languagesRow.under ? languagesRow.width : page.sp(260)
                placeholderText: "English, …"
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
                foreground: page.foreground
                onActiveFocusChanged: if (activeFocus && !page.settingsTyping) { page.settingsFinding = false; page.settingsFocus = page.settingsAt("languages"); page.settingsTyping = true }
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: function (event) { if (page.settingsKey(event)) event.accepted = true }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "shareProposals"
              hint: "The agent's proposals kept in the vault, so your other machines see the same ones. Off: each machine keeps its own."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingSwitch {
                page: settingsSheet.page
                on: page.shareProposalsOn
                tip: page.tip("Proposals on every machine: on or off", "settingsChange")
                onToggled: { page.settingsFocus = page.settingsAt("shareProposals"); page.toggleShareProposals(); settingsSheet.focusActive() }
              }
            }

            SettingRow {
              page: settingsSheet.page
              kind: "files"
              hint: "config.json is yours to edit by hand (the programs' paths, the daily notes' names, the planner's own model); "
                + "settings.json is what this page writes, and wins over it. " + page.homeShort(page.configFolder)
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "config.json"
                tip: "Open config.json"
                onClicked: { page.settingsFocus = page.settingsAt("files"); page.openSettingsFile("config.json") }
              }
              SettingLink {
                page: settingsSheet.page
                text: "the folder"
                tip: page.tip("The folder both are in, in the file manager", "settingsChange")
                onClicked: { page.settingsFocus = page.settingsAt("files"); page.openSettingsFolder() }
              }
            }

            // Where Longhand is a program of its own (Windows, a Linux
            // desktop): closing the window leaves it running, and on GNOME
            // no tray icon shows to quit it from (2026-12-09).
            SettingRow {
              page: settingsSheet.page
              kind: "quit"
              hint: "Closing the window leaves Longhand running, for its keys and its icon by the clock."
              onChosen: settingsSheet.focusActive()
              onFocused: function (it) { settingsSheet.rowFocused(it) }
              SettingLink {
                page: settingsSheet.page
                text: "Quit"
                tip: page.tip("Quit Longhand", "quit")
                onClicked: { page.settingsFocus = page.settingsAt("quit"); page.quitApp() }
              }
            }

            // Whether its instructions passed their eval cases: only once
            // there are cases, or a check has run.
            Text {
              visible: page.evalsKnown && page.settingsSection === "advanced" && page.settingsFilter.trim() === ""
              width: parent.width
              topPadding: page.sp(14)
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: "The agent's instructions change only by an edit you make, checked first against its eval cases "
                + "(longhand-agent eval run). Rate its replies beside the note; the weekly review collects what missed."
              color: page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Repeater {
              model: page.evalsKnown && page.settingsSection === "advanced" && page.settingsFilter.trim() === "" ? ["margin", "plan"] : []
              Text {
                required property var modelData
                width: parent.width
                visible: text !== ""
                topPadding: page.sp(4)
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: page.sayEvalState(modelData)
                // Only a failure is urgent: not checked yet is how it starts.
                color: text.indexOf("failed") >= 0 ? page.urgent : text.indexOf("passed") >= 0 ? page.dim : page.faint
                font.family: page.fontFamily
                font.styleName: page.fontStyle
                font.pixelSize: page.fs(Style.font.bodySmall)
              }
            }
          }
        }

        // What just happened, or why not: pinned above the keys, where it is
        // seen. At the end of the list it was below the fold with a calendar
        // or two, so a wrong address said nothing that could be read.
        Text {
          id: settingsNoteLine
          visible: page.settingsNote !== ""
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: settingsFoot.top
          anchors.bottomMargin: visible ? page.sp(8) : 0
          height: visible ? implicitHeight : 0
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: page.settingsNote
          color: page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        SettingsFoot {
          id: settingsFoot
          page: settingsSheet.page
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          readonly property string kind: { page.settingsFocus; page.calendarCount; return page.settingsPicked() }
          readonly property string around: " · Tab a section · " + page.keyName("settingsFind") + " finds · Esc back"
          keys: page.settingsFieldKind === "rename" ? "Enter renames “" + page.renamingName + "” · Esc keeps the old name"
            : page.settingsAsking >= 0 ? "Enter removes it · Esc keeps it"
            : page.settingsFinding ? "↑↓ what it found · Enter changes or opens it · Tab to the list · Esc empties the box"
            : page.settingsFilter.trim() !== "" && page.settingsFirst("") < 0 ? "Esc clears the find" + around
            : page.fontPicking !== "" ? "↑↓ a face · Enter takes it · Esc keeps the one in use"
            : kind === "field" && page.settingsTyping ? "Enter adds the calendar pasted · Esc out of the box · ↑↓ the settings"
            : kind === "exportAuthor" || kind === "languages" ? (page.settingsTyping ? "Enter keeps it · Esc as it was · ↑↓ the settings" : "↑↓ · " + page.keyName("settingsChange") + " writes in it" + around)
            : kind === "field" ? "↑↓ · " + page.keyName("settingsChange") + " or a paste: its address" + around
            : kind === "calendar" ? "↑↓ · " + page.keyName("settingsChange") + " fetches it · " + page.keyName("settingsShare") + " what the agent sees · "
              + page.keyName("settingsRename") + " renames · " + page.keyName("settingsForget") + " removes it" + around
            : kind === "notes" || kind === "inboxDir" || kind === "exportDir"
              ? "↑↓ · " + page.keyName("settingsChange") + " another folder · " + page.keyName("settingsOpenFolder") + " opens it" + around
            : kind === "version" || kind === "updateCheck" ? "↑↓ · " + page.keyName("settingsChange") + (kind === "version" ? " what's new" : " turns it on or off")
              + " · " + page.keyName("settingsFetch") + " looks now" + around
            : kind === "zoteroWrite" ? "↑↓ · " + page.keyName("settingsChange") + " turns it on or off" + around
            : kind === "theme" ? "↑↓ · " + page.keyName("settingsChange") + " the themes" + around
            : kind === "zoom" ? "↑↓ · ←→ smaller or larger · " + page.keyName("settingsChange") + " back to 100%" + around
            : kind === "font" || kind === "codeFont" ? "↑↓ · " + page.keyName("settingsChange") + " chooses another · " + page.keyName("settingsForget") + (kind === "codeFont" && page.noteService.pageCodeFont === "" ? " back to System" : " the page's own") + around
            : ["pointer", "weekStart", "exportLook", "effort", "updateMode"].indexOf(kind) >= 0 ? "↑↓ · ←→ or " + page.keyName("settingsChange") + " changes it" + around
            : ["sound", "inbox", "shareProposals"].indexOf(kind) >= 0 ? "↑↓ · " + page.keyName("settingsChange") + " turns it on or off" + around
            : "↑↓ · " + page.keyName("settingsChange") + (kind === "review" ? " reads it" : " opens it") + around
        }

      }
    }
  }
}
