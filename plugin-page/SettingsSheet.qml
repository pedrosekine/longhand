import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls as QC
import Qt.labs.folderlistmodel
import qs.Commons
import qs.Ui
import "Blocks.js" as Blocks
import "Bound.js" as Bound
import "Dates.js" as Dates
import "Days.js" as Days
import "Task.js" as Task
import "Authorship.js" as Authorship
import "Links.js" as Links
import "Shortcuts.js" as Sc

// Settings (Ctrl+, or "settings" at the sidebar's foot): calendars, the agent, sound
// Moved out of Page.qml on 2026-10-18 (tools/extract_sheet.py); `page` is
// the page itself.
BorderSurface {
  id: settingsSheet
  required property Item page
  readonly property var content: page.contentItem
  readonly property var pal: page.palette
  property alias settingsFieldRef: settingsField
  property alias settingsKeysRef: settingsKeys

  function focusActive() {
    var wantField = page.settingsPicked() === "field" || page.settingsFieldKind === "rename"
    if (wantField) settingsField.forceActiveFocus()
    else settingsKeys.forceActiveFocus()
  }
  function syncFocus() {
    if (!settingsSheet.visible) return
    var wantField = page.settingsPicked() === "field" || page.settingsFieldKind === "rename"
    if (wantField && settingsKeys.activeFocus) settingsField.forceActiveFocus()
    else if (!wantField && settingsField.activeFocus) settingsKeys.forceActiveFocus()
  }
  // The field, scrolled to: a rename of the first calendar opened a box
  // below the fold.
  function showField() { Qt.callLater(function () { settingsSheet.ensureVisible(fieldRow) }) }
  function ensureVisible(item) {
    if (!item || !settingsFlick) return
    var p = item.mapToItem(settingsBody, 0, 0)
    var top = p.y
    var bot = p.y + item.height
    if (top < settingsFlick.contentY) settingsFlick.contentY = Math.max(0, top)
    else if (bot > settingsFlick.contentY + settingsFlick.height) settingsFlick.contentY = Math.max(0, bot - settingsFlick.height)
  }
  Connections {
    target: page
    function onSettingsFocusChanged() { settingsSheet.syncFocus() }
    function onSettingsFieldKindChanged() { settingsSheet.syncFocus() }
  }

  Item {
    id: settingsKeys
    focus: true
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function (event) { if (page.settingsKey(event)) event.accepted = true }
  }

  // Not under the keys sheet: it is drawn in Settings' place, as over the
  // dashboard, and Settings is there again after it.
  visible: page.centerView === "settings" && page.settingsView === "main"
  x: page.wideX
  // Making room for the sidebar slides, as the note does (Page.qml, `sheet`).
  Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
  y: page.alongside ? 0 : page.sheetMargin
  width: page.wideWidth
  height: page.alongside ? content.height : content.height - page.sheetMargin * 2
  radius: page.alongside ? 0 : page.overlayRadius
  color: page.background
  borderSpec: page.cardSpec
  padding: page.sheetPadding

  MouseArea { anchors.fill: parent; onClicked: settingsSheet.focusActive() }

  Item {
    anchors.fill: parent
    anchors.topMargin: settingsSheet.contentTopInset
    anchors.rightMargin: settingsSheet.contentRightInset
    anchors.bottomMargin: settingsSheet.contentBottomInset
    anchors.leftMargin: settingsSheet.contentLeftInset

    Item {
      id: settingsColumn
      width: Math.min(parent.width, Math.round(page.measure * 1.45))
      x: Math.round((parent.width - width) / 2)
      height: parent.height

      Text {
        id: settingsTitle
        anchors.top: parent.top
        anchors.left: parent.left
        textFormat: Text.PlainText
        text: "SETTINGS"
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }

      Flickable {
        id: settingsFlick
        acceptedButtons: Qt.NoButton
        QC.ScrollBar.vertical: ScrollMark { page: settingsSheet.page }
        anchors.top: settingsTitle.bottom
        anchors.topMargin: page.sp(24)
        anchors.bottom: settingsNoteLine.visible ? settingsNoteLine.top : settingsFoot.top
        anchors.bottomMargin: page.sp(12)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: -page.sp(10)
        anchors.rightMargin: -page.sp(10)
        clip: true
        contentWidth: width
        contentHeight: settingsBody.implicitHeight + page.sp(8)
        boundsBehavior: Flickable.StopAtBounds
        TouchScroll { flickable: settingsFlick }

      Column {
        id: settingsBody
        x: page.sp(10)
        width: settingsFlick.width - page.sp(20)
        spacing: page.sp(8)

        // A section: drawn like a band in the dashboard.
        Text {
          textFormat: Text.PlainText
          text: "Calendar"
          color: pal.headings.length > 0 ? pal.headings[0] : page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: "Your calendars. Classes are matched to your projects by their course code, for the sidebar's next session; "
            + "for each calendar you choose what the agent sees. They are fetched when the page or the sidebar opens, "
            + "at most once an hour, and the addresses stay on this machine."
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        Item { width: 1; height: page.sp(4) }

        Text {
          visible: !!page.settingsState && !page.settingsState.configured
          width: parent.width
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
            readonly property bool lit: picked && page.here === "center" && settingsSheet.visible
            onPickedChanged: if (picked) settingsSheet.ensureVisible(calRow)
            onLitChanged: page.selected(calRow, "center", lit)
            Component.onCompleted: if (lit) page.selected(calRow, "center", true)
            width: parent.width
            height: calCol.implicitHeight + page.sp(16)

            Rectangle {
              anchors.fill: parent
              anchors.leftMargin: -page.sp(10)
              anchors.rightMargin: -page.sp(10)
              radius: Style.cornerRadius
              color: calRow.picked ? Style.selectedFill : calHover.hovered && page.handOn ? Style.hoverFill : "transparent"
            }
            HoverHandler { id: calHover; enabled: !calRow.picked }

            MouseArea {
              anchors.fill: parent
              cursorShape: calRow.picked ? Qt.ArrowCursor : Qt.PointingHandCursor
              onClicked: { page.settingsFocus = calRow.index; settingsSheet.focusActive() }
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

              // What the agent sees of it: the choice, and the way to change it.
              Row {
                spacing: page.sp(12)
                Text {
                  textFormat: Text.PlainText
                  text: page.sayShare(calRow.modelData)
                  color: calRow.modelData.agent === "all" ? page.foreground : page.dim
                  font.family: page.fontFamily
                  font.styleName: page.fontStyle
                  font.pixelSize: page.fs(Style.font.bodySmall)
                }
              }

              // Its verbs; while Del asks, the question and its answers.
              Flow {
                readonly property bool asking: page.settingsAsking === calRow.index
                width: parent.width
                spacing: page.sp(16)
                Text {
                  visible: parent.asking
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
                  Text {
                    required property var modelData
                    textFormat: Text.PlainText
                    text: modelData.text
                    color: actArea.containsMouse && page.handOn ? page.accent : page.faint
                    font.family: page.fontFamily
                    font.styleName: page.fontStyle
                    font.pixelSize: page.fs(Style.font.bodySmall)
                    MouseArea {
                      id: actArea
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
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
                      Tip {
                        host: page
                        shown: parent.containsMouse && modelData.act !== "yes" && modelData.act !== "no"
                        text: page.tip(modelData.text, modelData.act)
                      }
                    }
                  }
                }
              }
            }
          }
        }

        Item { width: 1; height: page.sp(4) }

        SettingRow {
          id: fieldRow
          page: settingsSheet.page
          kind: "field"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
        TextField {
          FieldMenu { page: settingsSheet.page; field: parent }
          id: settingsField
          width: fieldRow.width
          // Clicking or typing into the field picks its row so Enter adds it.
          onActiveFocusChanged: if (activeFocus && page.settingsFieldKind === "add" && page.settingsPicked() !== "field") page.settingsFocus = page.settingsAt("field")
          onTextChanged: {
            if (page.settingsRestoring) return
            if (page.settingsFieldKind === "add" && page.settingsNote !== "") page.settingsNote = ""   // typed again: the last word on it is old
            if (text !== "" && page.settingsFieldKind === "add") page.settingsFocus = page.settingsAt("field")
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

        Item { width: 1; height: page.sp(4) }

        Repeater {
          model: page.courseLines()
          Text {
            required property var modelData
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: modelData.text
            color: modelData.tone === "faint" ? page.faint : page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
        }

        Item { width: 1; height: page.sp(22) }

        // Where the notes are (2026-11-29): the first run's answer, seen and
        // changed here, so a wrong folder on day one is not for good; and
        // the folder itself, a key away.
        Text {
          textFormat: Text.PlainText
          text: "Your notes"
          color: pal.headings.length > 0 ? pal.headings[0] : page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }
        SettingRow {
          page: settingsSheet.page
          kind: "notes"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Text {
            width: Math.min(implicitWidth, parent.width)
            wrapMode: Text.WrapAnywhere
            textFormat: Text.PlainText
            text: page.sayNotes()
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            textFormat: Text.PlainText
            text: "another folder"
            color: notesArea.containsMouse && page.handOn ? page.accent : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            MouseArea {
              id: notesArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.settingsFocus = page.settingsAt("notes"); page.openNotes() }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("Keep each day's note in another folder", "settingsChange") }
            }
          }
          Text {
            textFormat: Text.PlainText
            text: "open it"
            color: openArea.containsMouse && page.handOn ? page.accent : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            MouseArea {
              id: openArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.settingsFocus = page.settingsAt("notes"); page.openNotesFolder() }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("The folder, in the file manager", "settingsOpenFolder") }
            }
          }
        }

        Item { width: 1; height: page.sp(22) }

        // The agent: which model answers first, then what it knows, may do
        // and search, the week's check-in, and — once it has eval cases or
        // a check has run — whether its instructions passed them, and the
        // week's review: the improvement loop, seen. On day one that loop
        // led the section in eval words a newcomer could not read
        // (2026-11-29, the sheet looked at).
        Text {
          textFormat: Text.PlainText
          text: "The agent"
          color: pal.headings.length > 0 ? pal.headings[0] : page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }
        // Which model answers, or none (2026-11-29): the first run's
        // question again, so its "not now" is never for good.
        SettingRow {
          page: settingsSheet.page
          kind: "model"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Text {
            width: Math.min(implicitWidth, parent.width)
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: page.sayModel()
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            textFormat: Text.PlainText
            text: page.modelChosen ? "change it" : "choose one"
            color: modelArea.containsMouse && page.handOn ? page.accent : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            MouseArea {
              id: modelArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.settingsFocus = page.settingsAt("model"); page.openModel() }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("Which model answers in the margin, or none", "settingsChange") }
            }
          }
        }
        // What it knows: a count here, the notebook itself one key away.
        SettingRow {
          page: settingsSheet.page
          kind: "notebook"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Text {
            width: Math.min(implicitWidth, parent.width)
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: page.sayNotebook()
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            textFormat: Text.PlainText
            text: "what it knows"
            color: knowsArea.containsMouse && page.handOn ? page.accent : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            MouseArea {
              id: knowsArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.settingsFocus = page.settingsAt("notebook"); page.openNotebook() }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("What the agent knows: its notes, to correct or forget", "settingsChange") }
            }
          }
        }
        SettingRow {
          page: settingsSheet.page
          kind: "autonomy"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Text {
            width: Math.min(implicitWidth, parent.width)
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: page.sayAutonomy()
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            textFormat: Text.PlainText
            text: "what it may do"
            color: mayArea.containsMouse && page.handOn ? page.accent : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            MouseArea {
              id: mayArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.settingsFocus = page.settingsAt("autonomy"); page.openAutonomy() }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("What it may do: each kind of action, ask me · do it and tell me · never", "settingsChange") }
            }
          }
        }
        SettingRow {
          page: settingsSheet.page
          kind: "search"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Text {
            width: Math.min(implicitWidth, parent.width)
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: page.saySearchFolders()
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            textFormat: Text.PlainText
            text: "what it may search"
            color: searchArea.containsMouse && page.handOn ? page.accent : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            MouseArea {
              id: searchArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.settingsFocus = page.settingsAt("search"); page.openSearchFolders() }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("What it may search: each folder of the vault, on or off", "settingsChange") }
            }
          }
        }
        // How it feels, once a week (2026-11-18): this week's answer, and
        // the check-in itself.
        SettingRow {
          page: settingsSheet.page
          kind: "checkin"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Text {
            width: Math.min(implicitWidth, parent.width)
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: page.sayCheckin()
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            textFormat: Text.PlainText
            text: "how it feels"
            color: feelArea.containsMouse && page.handOn ? page.accent : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            MouseArea {
              id: feelArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.settingsFocus = page.settingsAt("checkin"); page.openCheckin(false) }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("How Longhand feels: eight answers, once a week, and the weeks so far", "settingsChange") }
            }
          }
        }
        // Whether its instructions passed their eval cases: only once
        // there are cases, or a check has run.
        Text {
          visible: page.evalsKnown
          width: parent.width
          topPadding: page.sp(6)
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: "Its instructions change only by an edit you make, checked first against its eval cases "
            + "(longhand-agent eval run). Rate its replies beside the note; the weekly review collects what missed."
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
        Repeater {
          model: page.evalsKnown ? ["margin", "plan"] : []
          Text {
            required property var modelData
            width: parent.width
            visible: text !== ""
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
        // The week's review, a row ↑↓ reach, read in the sheet.
        SettingRow {
          visible: page.hasReview
          page: settingsSheet.page
          kind: "review"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Text {
            textFormat: Text.PlainText
            text: page.hasReview ? "The weekly review: " + page.fileName(page.agentChecks.latest_review) : ""
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            textFormat: Text.PlainText
            text: "read it"
            color: reviewArea.containsMouse && page.handOn ? page.accent : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            MouseArea {
              id: reviewArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.settingsFocus = page.settingsAt("review"); page.openReview() }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("The agent's latest weekly review, read here", "settingsChange") }
            }
          }
        }

        Item { width: 1; height: page.sp(22) }

        // The theme (2026-11-29; themes/README.md): off Omarchy a row, its
        // list one key away (ThemeSheet.qml); on Omarchy only the word that
        // the page is Omarchy's theme, which is changed there.
        Text {
          textFormat: Text.PlainText
          text: "Theme"
          color: pal.headings.length > 0 ? pal.headings[0] : page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: page.themesHere
            ? "The colours of the page, its popups and Longhand's icons. Each theme follows "
              + (page.onMac ? "macOS's" : page.onWindows ? "Windows'" : "your desktop's") + " light and dark, unless it says it is dark only."
            : "The page follows Omarchy's theme: change it there, and the page changes with it."
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        SettingRow {
          visible: page.themesHere
          page: settingsSheet.page
          kind: "theme"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Text {
            textFormat: Text.PlainText
            text: page.themeNameOf(page.themeKept)
            color: page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            textFormat: Text.PlainText
            text: page.sayModes(page.themeList[page.themeAt(page.themeKept)])
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            textFormat: Text.PlainText
            text: "change"
            color: themeArea.containsMouse && page.handOn ? page.accent : page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            MouseArea {
              id: themeArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.settingsFocus = page.settingsAt("theme"); page.openTheme() }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("The themes, each shown as you reach it", "settingsChange") }
            }
          }
        }

        // An Omarchy colors.toml on this machine wins over the pick, as it
        // did over the system's colours: said, so the list is not a mystery.
        Text {
          visible: page.themeFile !== ""
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: visible ? "Drawn in the colors.toml at " + page.themeFile + ", which wins over the theme picked here." : ""
          color: page.dim
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        Item { width: 1; height: page.sp(22) }

        Text {
          textFormat: Text.PlainText
          text: "Sound"
          color: pal.headings.length > 0 ? pal.headings[0] : page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: "A short, soft sound when you tick something. Never when you untick, never for what Longhand changes "
            + "itself, and never while notifications are silenced (Do Not Disturb)."
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        SettingRow {
          page: settingsSheet.page
          kind: "sound"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Text {
            textFormat: Text.PlainText
            text: page.settingsData.tickSound === false ? "Off" : "On"
            color: page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Repeater {
            model: [{ text: page.settingsData.tickSound === false ? "turn on" : "turn off", act: "settingsSound" },
                    { text: "hear it", act: "" }]
            Text {
              required property var modelData
              textFormat: Text.PlainText
              text: modelData.text
              color: soundArea.containsMouse && page.handOn ? page.accent : page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
              MouseArea {
                id: soundArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  page.settingsFocus = page.settingsAt("sound")
                  if (modelData.act === "settingsSound") page.toggleTickSound(); else page.playTick(true)
                  settingsSheet.focusActive()
                }
                Tip {
                  host: page
                  shown: parent.containsMouse
                  text: modelData.act !== "" ? page.tip("The tick's sound: on or off", "settingsChange") : "The tick, played once (even when it is off)"
                }
              }
            }
          }
        }

        Item { width: 1; height: page.sp(22) }

        // The pointer follows the keys (docs/navigation.md), as Hyprland's
        // follows the window.
        Text {
          textFormat: Text.PlainText
          text: "The pointer"
          color: pal.headings.length > 0 ? pal.headings[0] : page.accent
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: "The mouse pointer goes where the keys go" + ((page.onWindows || page.onMac || page.onLinuxDesktop) ? "" : ", as Hyprland's goes to the window you move to") + ": into the pane that has "
            + "the keys, onto the row selected in it, beside the note's cursor. Never while your hand is on the mouse."
          color: page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }

        SettingRow {
          page: settingsSheet.page
          kind: "pointer"
          onChosen: settingsSheet.focusActive()
          onFocused: function (it) { settingsSheet.ensureVisible(it) }
          Repeater {
            model: [{ mode: "panes", text: "pane changes only" }, { mode: "every", text: "every selection" }, { mode: "off", text: "off" }]
            Text {
              required property var modelData
              textFormat: Text.PlainText
              text: modelData.text
              color: page.pointerMode === modelData.mode ? page.foreground : pointerArea.containsMouse && page.handOn ? page.accent : page.faint
              font.underline: page.pointerMode === modelData.mode      // the one in use, as a level in what it may do
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
              MouseArea {
                id: pointerArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  page.settingsFocus = page.settingsAt("pointer")
                  page.setPointer(modelData.mode)
                  settingsSheet.focusActive()
                }
                Tip { host: page; shown: parent.containsMouse; text: page.tip("The pointer: " + modelData.text + " (picked: ←→, or the next one)", "settingsChange") }
              }
            }
          }
        }

        // Which Longhand this is, and the daily look for a newer one (SettingsUpdates.qml).
        SettingsUpdates { page: settingsSheet.page; sheet: settingsSheet }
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
        keys: page.settingsFieldKind === "rename" ? "Enter renames “" + page.renamingName + "” · Esc keeps the old name"
          : page.settingsAsking >= 0 ? "Enter removes it · Esc keeps it"
          : kind === "field" ? "Enter adds the calendar pasted · ↑↓ the settings · Esc back"
          : kind === "calendar" ? "↑↓ the settings · " + page.keyName("settingsChange") + " fetches it · " + page.keyName("settingsShare") + " what the agent sees · "
            + page.keyName("settingsRename") + " renames · " + page.keyName("settingsForget") + " removes it · Esc back"
          : kind === "notes" ? "↑↓ the settings · " + page.keyName("settingsChange") + " another folder · " + page.keyName("settingsOpenFolder") + " opens it · Esc back"
          : kind === "pointer" ? "↑↓ the settings · ←→ or " + page.keyName("settingsChange") + " changes it · Esc back"
          : kind === "version" || kind === "updateCheck" ? "↑↓ the settings · " + page.keyName("settingsChange") + (kind === "version" ? " what's new" : " turns it on or off") + " · " + page.keyName("settingsFetch") + " looks now · Esc back"
          : "↑↓ the settings · " + page.keyName("settingsChange") + (kind === "sound" ? " changes it" : kind === "review" ? " reads it" : " opens it") + " · Esc back"
      }
    }
  }
}
