import QtQuick
import qs.Commons
import "Links.js" as Links
import "Cites.js" as Cites

// Moved out of Page.qml on 2026-12-09 (the split of the page into its
// parts): the `@` / `[@` list under the note's line. `page` is the page.
//
// `@`: the projects, under the line, narrowing as you type. In
// the room the line opens for it, so it covers nothing. `[@`:
// the library's papers, the same way (citing, above).
Rectangle {
  id: mentionBox
  required property Item page
  readonly property bool cite: !!page.mention && !!page.mention.cite
  visible: !!page.mention && (page.mention.items.length > 0 || cite)
  x: page.gutter
  y: page.editorItem.roomRow >= 0 ? page.editorItem.roomTop + page.sp(4) : page.editorItem.cursorRect.y + page.editorItem.cursorRect.height + page.sp(4)
  // Papers in it (from `[@`, or `@` finding them): wide enough
  // for their titles.
  readonly property bool wide: cite || (!!page.mention && page.mention.items.some(function (x) { return !!x.paper || !!x.note }))
  // `@`'s one ranked list (sketch 2B, 2026-12-06): a small word
  // says what Enter writes, the grey words why the row is high.
  readonly property bool kinds: !cite && !!page.mention && page.mention.sign === "@"
  width: Math.min(page.editorItem.width, page.sp(wide ? 460 : 260))
  height: mentionCol.implicitHeight + page.sp(10)
  radius: Style.cornerRadius
  color: page.background
  border.width: 1
  border.color: page.faint
  z: 4
  Column {
    id: mentionCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: page.sp(6)
    anchors.rightMargin: page.sp(6)
    Repeater {
      model: page.mention ? page.mention.items : []
      Column {
        id: mentionItem
        required property var modelData
        required property int index
        width: mentionCol.width
        readonly property bool isPaper: !!modelData.paper
        readonly property bool isNote: !!modelData.note
        readonly property string why: modelData.why || ""
        Rectangle {
          width: parent.width
          height: Math.max(mentionRow.implicitHeight, citeRow.implicitHeight) + page.sp(4)
          radius: Style.cornerRadius
          color: page.mentionFocus === mentionItem.index ? page.selectedFill : mentionArea.containsMouse && page.handOn ? page.hoverFill : "transparent"
          Text {
            id: mentionKind
            visible: mentionBox.kinds
            x: page.sp(4)
            width: visible ? page.sp(40) : 0
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: mentionItem.isPaper ? "paper" : mentionItem.isNote ? "note" : modelData.make ? "new" : "project"
            elide: Text.ElideRight
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Text {
            id: mentionWhy
            visible: !mentionItem.isPaper && mentionItem.why !== ""
            anchors.right: parent.right
            anchors.rightMargin: page.sp(4)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: mentionItem.why
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
          Text {
            id: mentionRow
            visible: !mentionItem.isPaper
            anchors.left: parent.left
            anchors.right: mentionWhy.visible ? mentionWhy.left : parent.right
            anchors.leftMargin: page.sp(4) + mentionKind.width
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: mentionItem.isPaper ? "" : mentionItem.isNote ? modelData.name + (modelData.rel.indexOf("/") >= 0 ? "  · " + Links.folderOf(modelData.rel) : "")
              : modelData.make ? "+ make #" + modelData.tag + " a project"
              : "#" + modelData.tag + (modelData.name ? "  " + modelData.name : "")
            color: modelData.make ? page.dim : page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          // A paper: how it is cited, its title, what it has.
          Row {
            id: citeRow
            visible: mentionItem.isPaper
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: page.sp(4) + mentionKind.width
            anchors.rightMargin: page.sp(4)
            anchors.verticalCenter: parent.verticalCenter
            spacing: page.sp(8)
            readonly property var paper: mentionItem.isPaper ? mentionItem.modelData.paper : null
            Text {
              id: citeLabel
              textFormat: Text.PlainText
              text: citeRow.paper ? citeRow.paper.label : ""
              color: page.foreground
              width: Math.min(implicitWidth, citeRow.width * 0.45)
              elide: Text.ElideRight
              font.family: page.fontFamily
              font.styleName: "SemiBold"
              font.weight: Font.DemiBold
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              textFormat: Text.PlainText
              text: citeRow.paper ? citeRow.paper.title : ""
              color: page.dim
              width: Math.max(0, citeRow.width - citeLabel.width - citeHas.width - 2 * citeRow.spacing)
              elide: Text.ElideRight
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              id: citeHas
              // Under the chip "in the text" when it shows: its room kept.
              opacity: inTextChip.visible ? 0 : 1
              width: inTextChip.visible ? inTextChip.width : implicitWidth
              textFormat: Text.PlainText
              // Why it is high, else what it has.
              text: !citeRow.paper ? "" : mentionItem.why !== "" ? mentionItem.why : citeRow.paper.state === "here" ? "PDF here"
                : citeRow.paper.state === "elsewhere" || citeRow.paper.state === "lost" ? "PDF to get" : "reference"
              color: mentionItem.why !== "" || (citeRow.paper && citeRow.paper.state === "here") ? page.dim : page.faint
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
          }
          MouseArea {
            id: mentionArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: { page.mentionFocus = mentionItem.index; page.acceptMention(false) }
            Tip { host: page; shown: parent.containsMouse; text: mentionItem.isNote ? page.tip("Link it, " + page.noteLink(modelData.rel), "mentionPick")
              : mentionItem.isPaper ? page.tips([["Cite it, [@" + modelData.paper.key + "]", "citePick"], ["Cite it at a page", "citePage"], ["Cite it in the text", "citeInText"]])
              : modelData.make ? "Name it, and it is in the sidebar, @ and #"
              : page.mention && page.mention.atLineStart
              ? page.tips([["Write its #tag", "mentionPick"], ["New section", "mentionClass"]]) : page.tip("Write its #tag", "mentionPick") }
          }
          // In the text, for the mouse (2026-12-09): how it reads
          // that way, on the row under the hand or picked; a click
          // writes it so (Shift+Enter).
          Rectangle {
            id: inTextChip
            readonly property var paper: mentionItem.isPaper ? mentionItem.modelData.paper : null
            visible: !!paper && (page.mentionFocus === mentionItem.index || mentionArea.containsMouse || chipArea.containsMouse)
            anchors.right: parent.right
            anchors.rightMargin: page.sp(4)
            anchors.verticalCenter: parent.verticalCenter
            width: chipText.implicitWidth + page.sp(12)
            height: chipText.implicitHeight + page.sp(2)
            radius: Style.cornerRadius
            color: chipArea.containsMouse ? page.hoverFill : page.background
            border.width: 1
            border.color: chipArea.containsMouse ? page.accent : page.faint
            Text {
              id: chipText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: inTextChip.paper ? "in the text: " + Cites.shownText(Cites.shown("@" + inTextChip.paper.key,
                { narrative: true, keys: [{ key: inTextChip.paper.key }], locator: "" }, function () { return inTextChip.paper })) : ""
              color: chipArea.containsMouse ? page.foreground : page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: page.fs(Style.font.caption)
            }
            MouseArea {
              id: chipArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { page.mentionFocus = mentionItem.index; page.acceptMention(true) }
              Tip { host: page; shown: parent.containsMouse; text: page.tip("Cite it in the text, @" + (inTextChip.paper ? inTextChip.paper.key : ""), "citeInText") }
            }
          }
        }
      }
    }
    Text {
      width: parent.width
      topPadding: page.sp(4)
      // On the names' column, as everything in a list (2026-12-06).
      leftPadding: mentionBox.kinds ? page.sp(44) : mentionBox.cite ? page.sp(4) : 0
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: mentionBox.cite
        ? (page.mention.items.length > 0
           ? page.keyName("citePick") + " cites [@" + page.mention.items[Math.max(0, page.mentionFocus)].paper.key + "] · " + page.keyName("citePage") + " cites, then a page · " + page.keyName("citeInText") + " in the text · " + page.keyName("citeClose") + " leaves it"
           : page.mention.loading ? "reading the library…"
           : page.citesState === "off" ? "Zotero is turned off: no papers to cite · " + page.keyName("citeClose") + " leaves it"
           : (page.cites || []).length === 0 ? "no papers in the library yet (Zotero, Settings → Notes) · " + page.keyName("citeClose") + " leaves it"
           : "no paper matches “" + page.mention.query + "” · " + page.keyName("citeClose") + " leaves it")
        : page.mention && page.mention.items[page.mentionFocus] && page.mention.items[page.mentionFocus].paper
        ? page.keyName("mentionPick") + " cites [@" + page.mention.items[page.mentionFocus].paper.key + "] · " + page.keyName("citePage") + " cites, then a page · " + page.keyName("mentionClass") + " in the text · " + page.keyName("mentionClose") + " leaves it"
        : page.mention && page.mention.items[page.mentionFocus] && page.mention.items[page.mentionFocus].note
        ? page.keyName("mentionPick") + " links it, " + page.noteLink(page.mention.items[page.mentionFocus].rel) + " · " + page.keyName("mentionClose") + " leaves it"
        : page.mentionFocus < 0
        ? page.keyName("mentionDown") + " then " + page.keyName("mentionPick") + " makes it a project · " + page.keyName("mentionClose") + " leaves it"
        : page.mention && page.mention.items[page.mentionFocus] && page.mention.items[page.mentionFocus].make
        ? page.keyName("mentionPick") + " names the new project · " + page.keyName("mentionClose") + " leaves it"
        : page.mention && page.mention.atLineStart
        ? page.keyName("mentionPick") + " its tag · " + page.keyName("mentionClass") + " new section · " + page.keyName("mentionClose") + " leaves it"
        : page.keyName("mentionPick") + " its tag · " + page.keyName("mentionClose") + " leaves it"
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
  }
}
