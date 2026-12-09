import QtQuick
import QtQuick.Controls as QC
import qs.Commons

// A Zotero paper's card (2026-12-06, Pedro's pick D on the design canvas):
// what a paper of the project's Zotero collection has, said before anything
// is clicked. Zotero's own list shows whether an item can be read as a
// small icon and says a file is missing only once it is opened; here the
// picked paper says it in words: its PDF (on another computer, lost with
// its address kept, none), its DOI, how many entries Zotero has for it,
// its citation key, and what to do next, each with its key.
//
// It is a quiet card over the middle while a paper with no PDF here is
// picked in the project's list: the keys stay in the list (↑↓ walk the
// papers and the card follows), Enter does its first button (gets its PDF
// into Zotero, agent/getpdf.py, and says how that goes), Alt+B opens its
// address in the browser and takes the PDF from Downloads, Alt+O shows it
// in Zotero, Alt+C copies its [@key]. A click on a button does the same.
// `page` is the page; `paper` the row's paper (cli/longhand-read zotero_row).
Rectangle {
  id: card
  required property Item page
  readonly property var paper: page.zoteroCardPaper
  readonly property var zo: paper && paper.zotero ? paper.zotero : ({})
  readonly property var cite: paper && paper.cite ? paper.cite : ({})

  z: 85
  width: Math.min(page.sp(600), parent.width - page.sp(32))
  x: Math.round((parent.width - width) / 2)
  y: Math.max(page.sp(8), Math.min(page.sp(64), Math.round(parent.height * 0.09)))
  // No taller than the room under it: a long one scrolls inside, the
  // wheel or its bar (2026-12-09, the audit: its foot, and the buttons,
  // ran off the window's bottom on a short screen).
  height: Math.min(col.implicitHeight + page.sp(40), Math.max(page.sp(160), (parent ? parent.height : 0) - y - page.sp(16)))
  radius: page.overlayRadius
  color: page.background
  border.width: 1
  border.color: Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.16)
  clip: true

  // The press stays on the card (the note under it keeps its cursor).
  MouseArea { anchors.fill: parent; onWheel: function (wheel) { wheel.accepted = true } }

  readonly property var kinds: ({ journalArticle: "journal article", conferencePaper: "conference paper", book: "book",
    bookSection: "book chapter", thesis: "thesis", report: "report", webpage: "web page", preprint: "preprint",
    manuscript: "manuscript", magazineArticle: "magazine article", newspaperArticle: "newspaper article",
    presentation: "presentation", document: "document", blogPost: "blog post", dataset: "dataset", standard: "standard" })
  readonly property string kindSaid: card.kinds[card.zo.type] || String(card.zo.type || "").replace(/([A-Z])/g, " $1").toLowerCase()
  readonly property string label: String(card.cite.authors || "") !== "" ? (card.cite.authors + " " + (card.cite.year || "")).trim()
    : String(card.cite.year || "")
  readonly property string head: [card.label, card.kindSaid, String(card.zo.venue || "")]
    .filter(function (s) { return s !== "" }).join("  ·  ")
  readonly property string title: String(card.cite.title || card.paper && card.paper.title || (card.zo.source === "bib" ? "(no title in the .bib)" : "(no title in Zotero)"))
  readonly property string keyLine: (card.zo.citekey ? "[@" + card.zo.citekey + "]" : "")
    + (card.zo.copies > 1 ? (card.zo.citekey ? "  ·  " : "") + "in Zotero " + (card.zo.copies === 2 ? "twice" : card.zo.copies + " times") + ": shown as one paper" : "")
  readonly property string tidySaid: {
    var t = card.zo.tidy || []
    if (t.length === 0) return ""
    var twice = t.some(function (w) { return /^in Zotero/.test(w) }), rest = t.filter(function (w) { return !/^in Zotero/.test(w) })
    return [twice ? "In Zotero " + (card.zo.copies === 2 ? "twice" : card.zo.copies + " times") + ": merge them in Zotero's Duplicate Items" : "",
            rest.length ? card.cap(rest.join(", ")).replace(/\.$/, "") + (rest.length > 1 ? ": add them" : ": add it") + " in Zotero" : ""]
      .filter(function (x) { return x !== "" }).join(". ") + ". " + page.keyName("listZotero") + " shows it there."
  }
  // Where its file is, in a sentence, by what Zotero has (agent/zotero.py, `where`).
  readonly property string address: card.zo.state === "doi" ? "doi.org/" + card.zo.doi : String(card.zo.open || "")
  readonly property string pdfSaid: {
    var s = card.zo.state
    // A paper of a .bib in the project's folder (2026-12-08): its PDF is
    // saved beside the .bib, named by its key, as its others are.
    if (s === "bib") return "Not in the vault. Your bibliography (" + card.zo.bib + ") lists it; its PDF goes beside it, named "
      + card.zo.citekey + ".pdf like its others."
    if (s === "none" && card.zo.source === "bib") return "No file, no DOI or address: only what " + card.zo.bib + " says of it."
    if (s === "elsewhere") return "In Zotero, on another computer, not downloaded to this one. Zotero downloads it when it is opened there; then it is on the Shelf here."
    if (s === "lost") return "Not in Zotero's storage on any computer: the one that saved it never uploaded the file. Its address was kept, where it can be fetched again."
    if (s === "page") return "No PDF. Zotero saved a web page of it."
    if (s === "link") return "No PDF. Zotero has a link to it."
    if (s === "doi") return "No file. Zotero has its DOI, which leads to the publisher."
    return "No file and no address: only what Zotero knows of it (its title, authors, year)."
  }
  readonly property var facts: [
    { label: "PDF", value: card.pdfSaid },
    { label: card.zo.state === "lost" ? "Saved from" : "Address", value: card.zo.state === "none" || card.zo.state === "doi" || card.zo.state === "bib" && card.zo.doi ? "" : card.address,
      url: card.zo.state === "none" || card.zo.state === "doi" ? "" : card.address, tip: "Open it in the browser" },
    // The DOI a link to the article's page; copied with its key (Alt+D).
    { label: "DOI", value: card.zo.doi ? String(card.zo.doi) : "none", url: card.zo.doi ? "https://doi.org/" + card.zo.doi : "",
      tip: "Open the article's page" },
    // What its record in Zotero lacks (2026-12-08): fixed in Zotero, Alt+O shows it there.
    { label: "To tidy", value: card.tidySaid },
    { label: "Your reading", value: card.zo.group === "get" ? "not begun · it can be marked once its PDF is here" : "not begun · a reference: cite it with its key" }
  ].filter(function (f) { return f.value !== "" })
  // Getting its PDF (Page.zoteroGets): what is happening now, said under
  // the facts, and Enter's button by it.
  readonly property var got: { page.zoteroGets; return page.zoteroGetOf(card.paper) }
  readonly property string gotState: card.got ? String(card.got.state || "") : ""
  readonly property string gotSaid: !card.got || card.gotState === "getting" ? ""
    : card.gotState === "waiting" ? "Waiting. " + card.cap(card.got.say)
    : card.gotState === "unsure" ? "Is it this paper? " + card.cap(card.got.say)
    : card.gotState === "browser" ? "Only you can get it: " + card.cap(card.got.say) + " Enter opens its page, and Longhand takes it from Downloads."
    : card.gotState === "refused" ? "Zotero was told not to let Longhand add it. Enter asks Zotero again; choose Always Allow."
    : card.cap(card.got.say)
  function cap(t) { t = String(t || ""); return t.charAt(0).toUpperCase() + t.slice(1) + (/[.?!]$/.test(t) || t === "" ? "" : ".") }
  readonly property string enterSaid: card.zo.state === "elsewhere" ? "Download it in Zotero"
    : card.gotState === "getting" ? "Getting…"
    : card.gotState === "unsure" ? "Yes, it is this paper"
    : card.gotState === "waiting" ? "Try getting it again"
    : card.gotState === "browser" ? "Open its page"
    : card.gotState !== "" ? "Try again"
    : "Get the PDF"
  // While it is being got, its steps, a line each, and nothing else to
  // press (2026-12-06, Pedro: "as soon as it says getting, all the other
  // buttons can disappear"): done ✓, now ✱, still to come ○. Zotero's
  // question, when it asks, said loudest: it is answered in Zotero.
  readonly property bool busy: card.gotState === "getting"
  readonly property var stepRows: {
    if (!card.busy) return []
    var seen = (card.got.steps || []).map(function (s) { return s.step })
    var host = ""
    for (var i = 0; i < (card.got.steps || []).length; i++) if (card.got.steps[i].host) host = card.got.steps[i].host
    var looked = seen.indexOf("find") >= 0
    // Got with all of To get, it is not opened: the Shelf has it.
    var plan = (card.got.file ? [] : ["fetch"]).concat(looked ? ["find"] : []).concat(["check"]).concat(seen.indexOf("ask") >= 0 ? ["ask"] : []).concat(card.got.batch ? ["add"] : ["add", "open"])
    var words = { fetch: "Getting it" + (host && !looked ? " from " + host : ""),
                  find: "Looking for a free copy (OpenAlex, Europe PMC)" + (host && seen[seen.length - 1] === "fetch" ? ": trying " + host : ""),
                  check: "Checking it is this paper",
                  ask: "Zotero is asking whether Longhand may add files. Answer it in Zotero's window: choose Always Allow",
                  add: card.zo.source === "bib" ? "Saving it beside " + card.zo.bib : "Adding it to this paper in Zotero", open: "Opening it here" }
    var did = { fetch: looked ? "Not at its own addresses" : "Got it" + (host ? " from " + host : ""),
                find: "Got a free copy" + (host ? " from " + host : ""), check: "It is this paper", ask: "Zotero let Longhand in",
                add: card.zo.source === "bib" ? "Saved beside " + card.zo.bib : "Added to this paper in Zotero", open: "Opened" }
    var now = seen.length > 0 ? seen[seen.length - 1] : (card.got.file ? "check" : "fetch")
    if (now === "fetch" && looked) now = "find"
    var at = plan.indexOf(now)
    return plan.map(function (st, k) { return { step: st, words: k < at ? did[st] : words[st], mark: k < at ? "✓" : k === at ? "✱" : "○", now: k === at } })
  }
  // Longhand could not get it, or the person is getting it themself: the
  // ways to find it by hand are buttons too.
  readonly property bool byHand: ["waiting", "failed", "no", "refused", "browser"].indexOf(card.gotState) >= 0
  // The buttons; the first is Enter's (Page.openInProject). While it is
  // being got, one: stop it (2026-12-09, the audit: a slow fetch could not
  // be called off), Esc as in the list.
  readonly property var acts: card.busy ? [{ act: "calBack", words: "Stop", quiet: true, run: function () { page.stopZoteroGet() } }] : [
    { act: "listOpen", words: card.enterSaid, primary: true, run: function () { page.openInProject() } },
    { act: "", words: "Look at it first", shown: card.gotState === "unsure",
      run: function () { page.openOutside(card.got.file) } },
    { act: "listBrowser", words: card.zo.doi ? "Open the article's page" : "Open in the browser",
      shown: card.zo.state !== "elsewhere" && (card.zo.state !== "none" || !!card.zo.doi),
      run: function () { page.zoteroBrowser(card.paper) } },
    { act: "", words: "Stop waiting", quiet: true, shown: card.gotState === "waiting", run: function () { page.stopZoteroWait(card.paper) } },
    // Finding it by hand once Longhand could not (2026-12-06, Pedro).
    { act: "listScholar", words: "Search Google Scholar", shown: card.byHand, run: function () { page.zoteroScholar(card.paper) } },
    { act: "listCopyTitle", words: "Copy title", shown: card.byHand, run: function () { page.copyZoteroTitle(card.paper) } },
    { act: "listCopyDoi", words: "Copy DOI", shown: card.byHand && !!card.zo.doi, run: function () { page.copyZoteroDoi(card.paper) } },
    { act: "listZotero", words: "Show in Zotero", shown: card.zo.source !== "bib" && (card.zo.state !== "none" || card.gotState === ""), run: function () { page.showInZotero(card.paper) } },
    { act: "listCite", words: "Copy [@key]", shown: !!card.zo.citekey, run: function () { page.copyCite(card.paper) } },
    // The whole of To get from any of its papers (2026-12-08).
    { act: "listGetAll", words: "Get all of To get", quiet: true, shown: card.zo.group === "get" && card.gotState === "",
      run: function () { page.zoteroGetAll() } }
  ].filter(function (a) { return a.shown !== false })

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
      spacing: page.sp(6)
      Text {
        width: parent.width
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: (card.zo.group === "get" ? "TO GET" : "REFERENCE") + "  ·  " + card.head
        color: page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        elide: Text.ElideRight
        text: card.title
        color: titleArea.containsMouse ? page.accent : page.foreground
        // A click copies it (Alt+T), to search for it anywhere.
        MouseArea {
          id: titleArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.copyZoteroTitle(card.paper)
        }
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.title)
      }
      Text {
        width: parent.width
        visible: text !== ""
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: card.keyLine
        color: page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
      }
      Item { width: 1; height: page.sp(8) }
      Repeater {
        model: card.facts
        delegate: Row {
          required property var modelData
          width: col.width
          spacing: page.sp(12)
          Text {
            width: page.sp(96)
            textFormat: Text.PlainText
            text: modelData.label
            color: page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
          }
          Text {
            width: col.width - page.sp(108)
            textFormat: Text.PlainText
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: 4
            elide: Text.ElideRight
            text: modelData.value
            color: modelData.url && factArea.containsMouse ? page.accent : page.foreground
            font.underline: !!modelData.url && factArea.containsMouse
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: page.fs(Style.font.bodySmall)
            // An address or a DOI opens with a click, and Downloads is
            // watched for what comes of it.
            MouseArea {
              id: factArea
              anchors.fill: parent
              enabled: !!modelData.url
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { Qt.openUrlExternally(modelData.url); page.zoteroWatch(card.paper, "opened in your browser: download it there, and Longhand takes it from Downloads") }
              // Its hint, which was written and never shown (2026-12-09).
              Tip { host: card.page; shown: parent.containsMouse && !!modelData.tip; text: modelData.tip || "" }
            }
          }
        }
      }
      Text {
        width: parent.width
        visible: card.gotSaid !== ""
        topPadding: page.sp(8)
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: card.gotSaid
        color: card.gotState === "failed" || card.gotState === "refused" || card.gotState === "no" ? page.urgent : page.accent
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      Column {
        width: parent.width
        visible: card.busy
        topPadding: page.sp(10)
        spacing: page.sp(6)
        Repeater {
          model: card.stepRows
          delegate: Row {
            required property var modelData
            width: col.width
            spacing: page.sp(10)
            Text {
              width: page.sp(16)
              textFormat: Text.PlainText
              text: modelData.mark
              color: modelData.mark === "○" ? page.faint : page.accent
              font.family: page.fontFamily
              font.pixelSize: page.fs(Style.font.bodySmall)
            }
            Text {
              width: col.width - page.sp(26)
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: modelData.words + (modelData.now && modelData.step !== "ask" ? "…" : "")
              color: modelData.step === "ask" && modelData.now ? page.urgent : modelData.now ? page.foreground : page.dim
              font.family: page.fontFamily
              font.styleName: page.fontStyle
              font.weight: modelData.step === "ask" && modelData.now ? Font.DemiBold : Font.Normal
              font.pixelSize: page.fs(modelData.step === "ask" && modelData.now ? Style.font.body : Style.font.bodySmall)
            }
          }
        }
      }
      Item { width: 1; height: page.sp(10) }
      Flow {
        width: parent.width
        spacing: page.sp(10)
        Repeater {
          model: card.acts
          delegate: PageButton {
            required property var modelData
            page: card.page
            text: modelData.words
            key: { card.page.keysVersion; return modelData.act ? card.page.keyName(modelData.act) : "" }
            primary: !!modelData.primary
            quiet: !!modelData.quiet
            onClicked: modelData.run()
          }
        }
      }
    }
  }
}
