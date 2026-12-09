import QtQuick
import QtQuick.Controls as QC
import qs.Commons
import qs.Ui
import "Shortcuts.js" as Sc

// Adding a paper (2026-12-09; Pedro on the first Alt+N, which read the
// clipboard and said nothing more: "i don't see how the interface helps
// me visualize any of that", "but where do I paste the DOI?"). Alt+N in a
// project opens this card over the middle, as the update card is: a field
// to paste a DOI, an arXiv id or the article's link into (filled in when
// one was copied before the key), then what Longhand found for it (its
// title, who, when, where it was published) and what adding it does: a
// new item in the project's Zotero collection, or the item Zotero already
// has filed there too, no second copy. Enter adds it; its steps tick here
// (looked up, in Zotero, its PDF got, opened), and the card goes once the
// PDF opens. Esc closes it at any time: what was started goes on, said in
// the hint line. `page` is the page (Page.qml: addPaper*, zoteroAdd*).
Rectangle {
  id: card
  required property Item page
  readonly property string phase: page.addPhase
  readonly property var look: page.addLook
  readonly property var found: card.look && card.look.found ? card.look.found : ({})
  readonly property var result: page.addResult
  property alias fieldRef: field
  // The project it adds to: the one it was opened in while its paper is
  // on its way there (page.addTag), else the one open.
  readonly property string tag: ["adding", "getting", "needs", "done"].indexOf(card.phase) >= 0 && page.addTag !== "" ? page.addTag : page.projectTag

  // Over the middle only while the project it was opened in is: another
  // project, the dashboard or settings put it away (the work goes on,
  // said in the hint), the keys left where they went.
  Connections {
    target: card.page
    function onProjectTagChanged() { card.page.closeAddPaper(true) }
    function onProjectOpenChanged() { if (!card.page.projectOpen) card.page.closeAddPaper(true) }
    function onCenterViewChanged() { card.page.closeAddPaper(true) }
  }

  visible: page.addOpen
  z: 90
  width: Math.min(page.sp(620), parent.width - page.sp(32))
  x: Math.round((parent.width - width) / 2)
  y: Math.max(page.sp(8), Math.min(page.sp(64), Math.round(parent.height * 0.09)))
  // No taller than the room under it: the rest scrolls inside (2026-12-09,
  // the audit: a long title and its steps ran past the window's foot).
  height: Math.min(col.implicitHeight + page.sp(40), Math.max(page.sp(160), (parent ? parent.height : 0) - y - page.sp(16)))
  radius: page.overlayRadius
  color: page.background
  border.width: 1
  border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)
  clip: true

  // A click inside is no click outside; the wheel stays in the card.
  MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus(); onWheel: function (wheel) { wheel.accepted = true } }

  readonly property var kinds: ({ journalArticle: "journal article", conferencePaper: "conference paper", book: "book",
    bookSection: "book chapter", thesis: "thesis", report: "report", webpage: "web page", preprint: "preprint",
    magazineArticle: "magazine article", newspaperArticle: "newspaper article", dataset: "dataset", standard: "standard",
    document: "document" })
  readonly property string head: [[String(card.found.authors || ""), String(card.found.year || "")].join(" ").trim(),
    card.kinds[card.found.kind] || "", String(card.found.venue || "")].filter(function (s) { return s !== "" }).join("  ·  ")
  readonly property string coll: card.look ? String(card.look.collection || "") : ""
  readonly property string state: card.look ? String(card.look.state || "") : ""
  readonly property bool shown: card.look !== null && ["found", "adding", "getting", "done", "needs"].indexOf(card.phase) >= 0
  // What adding it does, before Enter: where it goes, then its PDF.
  readonly property var facts: !card.shown ? [] : [
    { label: "Goes to", value: card.state === "there" ? "It is in Zotero › " + card.coll + " already"
        : card.state === "elsewhere" ? "Zotero › " + card.coll + ": the item your Zotero has"
          + (card.look.where && card.look.where.length ? " (in " + card.look.where.join(", ") + ")" : "") + " gets filed there too, no second copy"
        : "Zotero › " + card.coll + " · a new item" },
    { label: "Its PDF", value: card.state === "there" || card.look.pdf ? (card.look.pdf ? "In Zotero already" : "Not got yet: Enter on its row in the list gets it")
        : "Longhand gets it once it is in Zotero (a free copy, else its page in your browser) and opens it here" },
    { label: "Cite it as", value: card.look.citekey ? "[@" + card.look.citekey + "]" : "" }
  ].filter(function (f) { return f.value !== "" })
  // Its steps, once Enter is pressed: done ✓, now ✱, still to come ○.
  readonly property var steps: {
    if (["adding", "getting", "done", "needs"].indexOf(card.phase) < 0) return []
    var filing = card.state === "elsewhere", pdfToo = card.state !== "there" && !(card.look && card.look.pdf)
    var asked = page.addSteps.indexOf("ask") >= 0
    var plan = [{ k: "look", did: "Found it" + (card.found.doi ? " on doi.org" : " on its page") }]
    if (asked) plan.push({ k: "ask", now: "Zotero is asking whether Longhand may add papers. Answer it in Zotero's window: choose Always Allow", did: "Zotero let Longhand in" })
    plan.push({ k: "add", now: filing ? "Filing it in " + card.coll : "Adding it to Zotero, in " + card.coll,
                did: filing ? "Filed in " + card.coll + " (Zotero had it)" : "Added to Zotero, in " + card.coll })
    if (pdfToo) {
      plan.push({ k: "get", now: "Getting its PDF", did: "Got its PDF, in Zotero now" })
      plan.push({ k: "open", now: "Opening it here", did: "Opened" })
    }
    var at = card.phase === "done" ? plan.length
      : card.phase === "getting" ? plan.findIndex(function (p) { return p.k === "get" })
      : card.phase === "needs" ? plan.findIndex(function (p) { return p.k === "get" })
      : (page.addSteps.length ? plan.findIndex(function (p) { return p.k === page.addSteps[page.addSteps.length - 1] }) : 1)
    if (at < 0) at = plan.length
    return plan.map(function (p, i) {
      return { k: p.k, mark: i < at ? "✓" : i === at ? (card.phase === "needs" ? "!" : "✱") : "○",
               words: i < at ? p.did : p.now || p.did, now: i === at && card.phase !== "needs" }
    })
  }
  readonly property string enterSaid: card.phase === "" ? "Find it"
    : card.phase === "looking" ? ""
    : card.phase === "failed" ? "Try again"
    : card.phase === "found" ? (card.state === "there" ? "Show it in the list" : card.state === "elsewhere" ? "File it in " + card.coll : "Add to Zotero")
    : card.phase === "adding" || card.phase === "getting" ? ""
    : "Show it in the list"

  // One in, or one Zotero had: another can follow (Alt+N, as it opened).
  readonly property bool another: card.phase === "done" || card.phase === "needs"
    || card.phase === "found" && card.state === "there"

  Flickable {
    id: scroller
    anchors.fill: parent
    acceptedButtons: Qt.NoButton
    QC.ScrollBar.vertical: ScrollMark { page: card.page }
    contentWidth: width
    contentHeight: col.implicitHeight + page.sp(40)
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    Column {
      id: col
      x: page.sp(22)
      y: page.sp(20)
      width: card.width - page.sp(44)
      spacing: page.sp(8)
      Text {
        width: parent.width
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: "ADD A PAPER TO #" + card.tag.toUpperCase()
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.letterSpacing: page.fs(Style.font.caption) * 0.06
        font.pixelSize: page.fs(Style.font.caption)
      }
      TextField {
        FieldMenu { page: card.page; field: parent }
        id: field
        width: parent.width
        text: page.addText
        readOnly: card.phase === "adding" || card.phase === "getting"
        placeholderText: "paste a DOI, an arXiv id or the article's link"
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.body)
        foreground: page.foreground
        onTextEdited: page.addPaperTyped(text)
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function (event) { if (page.addPaperKey(event)) event.accepted = true }
      }
      Text {
        width: parent.width
        visible: text !== ""
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: card.phase === "" && field.text.trim() === ""
          ? "Copy a paper's DOI or its link in the browser, then paste it here (" + Sc.show("Ctrl+V") + "). Copied before pressing " + page.keyName("listAddPaper") + "? It is filled in for you."
          : card.phase === "looking" ? "Looking it up…"
          : card.phase === "failed" ? page.addSay
          : ""
        color: card.phase === "failed" ? page.urgent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      // What it found.
      Item { width: 1; height: page.sp(4); visible: card.shown }
      Text {
        width: parent.width
        visible: card.shown
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        elide: Text.ElideRight
        text: String(card.found.title || "(no title)")
        color: page.foreground
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.title)
      }
      Text {
        width: parent.width
        visible: card.shown && card.head !== ""
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: card.head
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      Item { width: 1; height: page.sp(4); visible: card.facts.length > 0 && card.steps.length === 0 }
      Repeater {
        model: card.steps.length === 0 ? card.facts : []
        delegate: Row {
          required property var modelData
          width: col.width
          spacing: page.sp(12)
          Text {
            width: page.sp(84)
            textFormat: Text.PlainText
            text: modelData.label
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            width: col.width - page.sp(96)
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: modelData.value
            color: page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
        }
      }
      // Its steps, once Enter was pressed.
      Column {
        width: parent.width
        visible: card.steps.length > 0
        topPadding: page.sp(6)
        spacing: page.sp(6)
        Repeater {
          model: card.steps
          delegate: Row {
            required property var modelData
            width: col.width
            spacing: page.sp(10)
            Text {
              width: page.sp(16)
              textFormat: Text.PlainText
              text: modelData.mark
              color: modelData.mark === "○" ? page.faint : modelData.mark === "!" ? page.urgent : page.accent
              font.family: page.fontFamily
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              width: col.width - page.sp(26)
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: modelData.words + (modelData.now && modelData.k !== "ask" ? "…" : "")
              color: modelData.k === "ask" && modelData.now ? page.urgent : modelData.now ? page.foreground : modelData.mark === "○" ? page.faint : page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.weight: modelData.k === "ask" && modelData.now ? Font.DemiBold : Font.Normal
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
          }
        }
      }
      // Longhand could not get its PDF: what to do, said.
      Text {
        width: parent.width
        visible: card.phase === "needs" && page.addSay !== ""
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: page.addSay
        color: page.accent
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      Item { width: 1; height: page.sp(6) }
      Flow {
        width: parent.width
        spacing: page.sp(10)
        PageButton {
          page: card.page
          visible: card.enterSaid !== ""
          text: card.enterSaid
          key: "Enter"
          primary: true
          onClicked: page.addPaperGo()
        }
        PageButton {
          page: card.page
          visible: card.another
          text: "Add another"
          key: { card.page.keysVersion; return card.page.keyName("listAddPaper") }
          onClicked: page.addAnother()
        }
        PageButton {
          page: card.page
          text: card.phase === "adding" || card.phase === "getting" ? "Close, it goes on" : "Close"
          key: "Esc"
          quiet: true
          onClicked: page.closeAddPaper()
        }
      }
    }
  }
}
