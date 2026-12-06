import QtQuick
import QtQuick.Pdf
import qs.Commons

// The peek (2026-12-06, Pedro's pick 1A on the canvas,
// docs/explorations/peek-beside): a card under a citation's or a link's
// line, opened by a click on it or Alt+Enter, saying what it is before it
// is opened. A paper: its name, authors, year, where it was published,
// its projects, whether its PDF is here and how often this note cites it,
// beside its first page. A note: its first lines. Its buttons say their
// keys: Enter opens it here, Shift+Enter beside the note, Esc closes it.
// The keys stay in the note (Page.qml, peekKey), so typing on closes it.
Rectangle {
  id: card
  required property Item page
  readonly property var t: page.peek
  readonly property var paper: t && t.kind === "paper" ? t.paper : null
  readonly property string pdfPath: !t ? "" : t.kind === "pdf" ? page.absPath(t.rel) : paper && t.rel !== "" ? page.absPath(t.rel) : ""
  visible: !!t
  width: Math.min(parent ? parent.width : page.sp(600), page.sp(620))
  height: column.implicitHeight + page.sp(24)
  radius: Style.cornerRadius
  color: page.background
  border.width: 1
  border.color: page.border
  z: 4

  Column {
    id: column
    x: page.sp(14)
    y: page.sp(12)
    width: card.width - page.sp(28)
    spacing: page.sp(8)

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
        font.pixelSize: Math.round(page.fs(Style.font.caption) * 0.9)
      }
      Text {
        id: nameWord
        textFormat: Text.PlainText
        text: card.t ? card.t.name : ""
        color: page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.weight: Font.DemiBold
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      Text {
        anchors.baseline: nameWord.baseline
        width: Math.max(0, parent.width - kindWord.width - nameWord.width - parent.spacing * 2)
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: card.t && card.t.kind === "note" ? card.t.rel.replace(/[^/]*$/, "") : ""
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
    }

    Row {
      width: parent.width
      spacing: page.sp(14)
      // Its first page, when it is here.
      Rectangle {
        id: thumb
        visible: card.pdfPath !== ""
        width: visible ? page.sp(110) : 0
        height: page.sp(142)
        color: "white"
        border.width: 1
        border.color: page.border
        Loader {
          anchors.fill: parent
          anchors.margins: 1
          active: card.pdfPath !== ""
          sourceComponent: Component {
            Item {
              PdfDocument { id: doc; source: "file://" + card.pdfPath }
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
      // A paper: its title whole, then what it is, a fact a line.
      Column {
        visible: !!card.paper
        width: parent.width - thumb.width - (thumb.visible ? parent.spacing : 0)
        spacing: page.sp(5)
        Text {
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: card.paper ? card.paper.title : ""
          color: page.foreground
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.body)
        }
        Repeater {
          model: {
            var p = card.paper
            if (!p) return []
            var out = [[p.authors, p.year, p.venue].filter(function (x) { return !!x }).join(" · ")]
            if ((p.projects || []).length) out.push("in " + p.projects.map(function (x) { return "#" + x }).join(" "))
            out.push(p.state === "here" ? "PDF here" + (card.t.page > 0 ? " · opens at p. " + card.t.page : "")
                     : !p.select ? (p.say || "no PDF here")
                     : (p.say || "a reference only") + " · opening it shows it in Zotero")
            // What is marked in it (its reading notes).
            if (p.h > 0 || p.q > 0)
              out.push("your notes: " + [p.h > 0 ? p.h + (p.h === 1 ? " highlight" : " highlights") : "",
                                         p.q > 0 ? p.q + (p.q === 1 ? " question" : " questions") : ""].filter(function (x) { return x }).join(" · "))
            var n = page.citedHere(p.key)
            if (n > 0) out.push("cited " + (n === 1 ? "once" : n + " times") + " in this note")
            return out
          }
          Text {
            required property string modelData
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: modelData
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.caption)
          }
        }
      }
      // A note's first lines, scrolled with ↑↓.
      Item {
        visible: !card.paper
        width: parent.width - thumb.width - (thumb.visible ? parent.spacing : 0)
        height: Math.min(page.sp(150), inner.implicitHeight)
        clip: true
        Text {
          id: inner
          y: -Math.min(page.peekScroll, Math.max(0, implicitHeight - parent.height))
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: card.t && card.t.kind === "note" ? Text.MarkdownText : Text.PlainText
          text: !card.t ? "" : card.t.kind === "note" ? (page.peekText !== "" ? page.peekText : "…") : card.t.rel
          color: page.foreground
          lineHeight: 1.2
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.caption)
        }
      }
    }

    Rectangle { width: parent.width; height: 1; color: page.border }

    Row {
      spacing: page.sp(8)
      PageButton {
        page: card.page
        small: true
        text: "open here"
        key: card.page.keyName("peekHere")
        onClicked: card.page.peekGo(false)
      }
      PageButton {
        page: card.page
        small: true
        visible: !card.paper || card.t.rel !== ""
        text: "open beside"
        key: card.page.keyName("peekBeside")
        onClicked: card.page.peekGo(true)
      }
      PageButton {
        page: card.page
        small: true
        quiet: true
        text: "close"
        key: card.page.keyName("peekClose")
        onClicked: card.page.peek = null
      }
    }
  }
}
