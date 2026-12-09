import QtQuick
import QtQuick.Pdf
import qs.Commons
import "Links.js" as Links

// The peek (2026-12-06, Pedro's pick 1A on the canvas,
// docs/explorations/peek-beside): a card under a citation's or a link's
// line, opened by a click on it or Alt+Enter, saying what it is before it
// is opened. Drawn as the canvas drew it (the first build was a box of the
// file's lines at the note's size, with big buttons; Pedro: "very
// different than the prototypes"): one line saying what it is, its name
// and title; a line of facts; its first page beside what it holds; the
// keys in a quiet line at its foot.
//   A paper (a link to its PDF or its reading notes peeks as the paper
//     too): its venue, projects, whether its PDF is here, what its reading
//     notes hold, how often this note cites it; beside its first page, its
//     whole title when the head cut it short, and its marks.
//   Any other note: its folder and #tags, its first lines as words.
// Enter opens it here (a paper: in a tab), Shift+Enter in a tab beside the
// note, F2 edits a citation, Esc closes it, ↑↓
// scroll what is longer than the card; the keys stay in the note (Page.qml,
// peekKey), so typing on closes it.
Rectangle {
  id: card
  required property Item page
  readonly property var t: page.peek
  readonly property var paper: t && t.kind === "paper" ? t.paper : null
  readonly property bool isNote: !!t && t.kind === "note"
  readonly property string pdfPath: !t ? "" : t.kind === "pdf" ? page.absPath(t.rel)
    : paper && paper.state === "here" && paper.path ? page.absPath(paper.path) : ""
  readonly property var marks: page.peekMarks || []
  readonly property int small: page.fs(Style.font.caption)
  // How far what is beside the first page scrolls: ↓ stops there, so ↑
  // comes back at once (2026-12-09, the audit: ↓ ran on past the end).
  readonly property real scrollMax: Math.max(0, inner.implicitHeight - room.height)
  // What Enter does, said as it is: a paper with no PDF here is shown in
  // Zotero, or its reading notes open, or there is nothing to open
  // (2026-12-09, the audit: "open here" said the same for each).
  readonly property string hereSays: {
    var t = card.t
    if (!t) return ""
    if (t.kind === "paper" && t.rel !== "") return "open in a tab"
    if (!t.link || t.link.kind !== "cite" || t.kind !== "paper") return "open here"
    var p = card.paper || {}
    return p.select ? "show in Zotero" : p.note ? "open its reading notes" : ""
  }
  visible: !!t
  width: Math.min(parent ? parent.width : page.sp(600), page.sp(620))
  height: column.implicitHeight + page.sp(22)
  radius: Style.cornerRadius
  color: page.background
  border.width: 1
  border.color: page.border
  z: 4

  // What it is, in facts: the canvas's grey line.
  readonly property string facts: {
    var t = card.t, p = card.paper, out = []
    if (!t) return ""
    if (card.isNote) {
      var dir = t.rel.replace(/\/?[^/]*$/, "")
      if (dir !== "") out.push(dir)
    } else if (p) {
      if (p.venue) out.push(p.venue)
    }
    var tags = card.isNote ? (card.page.peekTags || []) : p ? (p.projects || []) : []
    if (tags.length) out.push("in " + tags.map(function (x) { return "#" + x }).join(" "))
    if (p) {
      out.push(p.state === "here" ? "PDF here" + (t.page > 0 ? " · opens at p. " + t.page : "")
                                  : (p.say || "a reference only"))
    }
    var h = p ? p.h || 0 : 0, q = p ? p.q || 0 : 0
    if (h > 0 || q > 0)
      out.push([h > 0 ? h + (h === 1 ? " highlight" : " highlights") : "", q > 0 ? q + (q === 1 ? " question" : " questions") : ""]
               .filter(function (x) { return x }).join(" · "))
    else if (card.marks.length) out.push(card.marks.length === 1 ? "1 mark" : card.marks.length + " marks")
    var n = p ? card.page.citedHere(p.key) : 0
    if (n > 0) out.push("cited " + (n === 1 ? "once" : n + "×") + " in this note")
    return out.join(" · ")
  }

  Column {
    id: column
    x: page.sp(16)
    y: page.sp(12)
    width: card.width - page.sp(32)
    spacing: page.sp(8)

    // PAPER  Moser et al. 2023  An Individual-Oriented Algorithm for …
    Row {
      width: parent.width
      spacing: page.sp(10)
      Text {
        id: kindWord
        anchors.baseline: nameWord.baseline
        textFormat: Text.PlainText
        text: !card.t ? "" : card.t.kind === "paper" ? "PAPER" : card.t.kind === "pdf" ? "PDF" : "NOTE"
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.letterSpacing: page.sp(0.6)
        font.pixelSize: Math.round(card.small * 0.85)
      }
      Text {
        id: nameWord
        width: Math.min(implicitWidth, parent.width - kindWord.width - parent.spacing)
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: card.t ? card.t.name : ""
        color: page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.weight: Font.DemiBold
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      Text {
        id: titleWord
        anchors.baseline: nameWord.baseline
        width: Math.max(0, parent.width - kindWord.width - nameWord.width - parent.spacing * 2)
        visible: width > page.sp(40)
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: card.paper ? card.paper.title : ""
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
    }

    Text {
      width: parent.width
      visible: text !== ""
      wrapMode: Text.Wrap
      textFormat: Text.PlainText
      text: card.facts
      color: page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: card.small
    }

    Row {
      width: parent.width
      spacing: page.sp(14)
      // Its first page, when it is here.
      Rectangle {
        id: thumb
        visible: card.pdfPath !== ""
        width: visible ? page.sp(92) : 0
        height: page.sp(122)
        radius: 2
        color: "white"
        border.width: 1
        border.color: page.border
        Loader {
          anchors.fill: parent
          anchors.margins: 1
          active: card.pdfPath !== ""
          sourceComponent: Component {
            Item {
              PdfDocument { id: doc; source: Links.fileUrl(card.pdfPath) }
              PdfPageImage {
                anchors.fill: parent
                document: doc
                currentFrame: 0
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                sourceSize.width: Math.round(width * 2)
              }
            }
          }
        }
      }
      // Beside it: a paper's whole title, then the marks or the first
      // lines, scrolled with ↑↓.
      Item {
        id: room
        width: parent.width - thumb.width - (thumb.visible ? parent.spacing : 0)
        height: Math.max(thumb.visible ? thumb.height : 0, Math.min(page.sp(150), inner.implicitHeight))
        clip: true
        // The wheel scrolls it too, as far as it goes (2026-12-09, the
        // audit: only ↑↓ did).
        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.NoButton
          onWheel: function (w) {
            if (card.scrollMax <= 0) { w.accepted = false; return }
            var by = w.pixelDelta.y !== 0 ? -w.pixelDelta.y : -w.angleDelta.y / 120 * page.sp(40)
            page.peekScroll = Math.max(0, Math.min(card.scrollMax, page.peekScroll + by))
          }
        }
        Column {
          id: inner
          y: -Math.min(page.peekScroll, card.scrollMax)
          width: parent.width
          spacing: page.sp(6)
          Text {
            width: parent.width
            // Whole, when the head had to cut it short.
            visible: !!card.paper && text !== "" && (titleWord.truncated || !titleWord.visible)
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: card.paper ? card.paper.title : ""
            color: page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: card.small
          }
          Text {
            visible: card.marks.length > 0
            textFormat: Text.PlainText
            text: "YOUR MARKS"
            color: page.faint
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.letterSpacing: page.sp(0.6)
            font.pixelSize: Math.round(card.small * 0.85)
          }
          Repeater {
            model: card.marks
            Text {
              required property var modelData
              width: inner.width
              wrapMode: Text.Wrap
              maximumLineCount: 2
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: (modelData.page ? modelData.page + " · " : "") + modelData.text
              color: page.foreground
              lineHeight: 1.1
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: card.small
            }
          }
          // Any other note: its first lines, as words.
          Text {
            width: parent.width
            visible: card.isNote && card.marks.length === 0
            wrapMode: Text.Wrap
            textFormat: Text.MarkdownText
            text: page.peekText !== "" ? page.peekText : "…"
            color: page.foreground
            lineHeight: 1.15
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: card.small
          }
          Text {
            width: parent.width
            visible: !!card.t && card.t.kind === "pdf"
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: card.t ? card.t.rel : ""
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: card.small
          }
        }
      }
    }

    // The keys, quiet, as the canvas has them: Enter open here · Shift+Enter
    // open beside · ↑ ↓ scroll · Esc close. Each is also a click.
    Rectangle { width: parent.width; height: 1; color: page.border }
    Flow {
      width: parent.width
      spacing: page.sp(14)
      Repeater {
        model: {
          // A paper opens one way, as a tab; a note here or beside.
          var paperHere = !!card.t && card.t.kind === "paper" && card.t.rel !== ""
          // One verb for a sheet beside the note, a tab (2026-12-07, the
          // review: "as a tab", "beside" and "here" named the same thing).
          var out = card.hereSays !== "" ? [{ act: "peekHere", words: card.hereSays }] : []
          if (!paperHere && (!card.t || card.t.kind !== "paper")) out.push({ act: "peekBeside", words: "open in a tab" })
          // A citation's card: the way to edit it (it is one piece to the arrows).
          if (card.t && card.t.link && card.t.link.kind === "cite") out.push({ act: "citeEdit", words: "edit" })
          // Its other form (2026-12-09): "(Gero 1996)" or "Gero (1996)".
          if (card.t && card.t.link && card.t.link.kind === "cite" && card.t.link.keys.length === 1)
            out.push({ act: "citeForm", words: card.t.link.narrative ? "in brackets" : "in the text" })
          if (inner.implicitHeight > room.height + 2) out.push({ act: "scroll", words: "scroll" })
          out.push({ act: "peekClose", words: "close" })
          return out
        }
        Item {
          id: hint
          required property var modelData
          width: hintRow.implicitWidth
          height: hintRow.implicitHeight
          Row {
            id: hintRow
            spacing: page.sp(6)
            opacity: hintMouse.containsMouse ? 1 : 0.85
            KeyCaps {
              page: card.page
              size: Math.round(card.small * 0.92)
              parts: hint.modelData.act === "scroll" ? [card.page.keyName("peekUp"), card.page.keyName("peekDown")]
                : card.page.keyName(hint.modelData.act).split(/\+(?=.)/)
              anchors.verticalCenter: parent.verticalCenter
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: hint.modelData.words
              color: hintMouse.containsMouse ? page.foreground : page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.pixelSize: card.small
            }
          }
          MouseArea {
            id: hintMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: hint.modelData.act !== "scroll"
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
              if (hint.modelData.act === "peekHere") card.page.peekGo(false)
              else if (hint.modelData.act === "peekBeside") card.page.peekGo(true)
              else if (hint.modelData.act === "citeEdit") card.page.peekEditCite()
              else if (hint.modelData.act === "citeForm") card.page.peekCiteForm()
              else card.page.peek = null
            }
          }
        }
      }
    }
  }
}
