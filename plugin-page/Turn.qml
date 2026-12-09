import QtQuick
import qs.Commons

// One turn of the one conversation, as every pane of the agent draws it
// (docs/agent.md, "One conversation", slice 2, 2026-11-18): the day's chat,
// a note's or a paper's, a block's in the margin, a task's beside the
// dashboard. Over it, what it pointed at (its chips, as sent) and, when it
// was said somewhere else than the pane is, where and when — "about this"
// is every turn about the thing, read from the one conversation's log, not
// only this place's own. Then the words (ChatTurn), and under an answer
// what it proposed that local code did not offer, and what it looked up to
// answer. Cards and ratings stay with the pane: each acts on its own place.
Column {
  Later { id: later }   // Qt.callLater that goes with this when it is taken away (Later.qml)
  id: turn
  required property Item page
  property var t: ({})                 // { role, text, error, refs, block, who, settled, revised, unoffered, elsewhere, place, when }
  property string pane: "day"          // whose box an answer to its words goes above: "day" or "margin"
  property Flickable flick: null       // scrolled to this turn when a quote of it is followed
  property int railRoom: 0             // beside a paper's answer: the rail of its quotes (ChatTurn)
  // On a turn that could not be answered: the message it was to answer,
  // to send again or put back in the box (2026-12-09); "" offers neither.
  property string asked: ""
  signal linkActivated(string link)
  // Under the hand: an answer's "copy" shows (2026-12-09).
  HoverHandler { id: turnHover }
  readonly property bool handHere: turnHover.hovered && page.handOn
  // Its code, the fenced blocks' insides, for "copy code".
  readonly property string code: {
    if (mine || !t.text) return ""
    var out = [], re = /```[^\n]*\n([\s\S]*?)```/g, m
    while ((m = re.exec(String(t.text))) !== null) out.push(m[1].replace(/\n$/, ""))
    return out.join("\n\n")
  }
  property bool errorWhole: false       // the failure's own words, all of them

  readonly property bool mine: t.role !== "agent"
  readonly property bool away: !!t.elsewhere
  // A message answering passages (2026-11-18): each answer under the
  // passage it answers, the quote dim above it; what was said under no
  // quote last. A message with no quote is one part.
  readonly property var parts: mine ? page.passageParts(t.text || "") : []
  readonly property bool answers: parts.length > 1 || (parts.length === 1 && parts[0].quote !== "")
  // An answer to several replies, in its parts (Page.answerParts).
  readonly property var split: !mine && !away && !t.error ? page.answerParts(turn.pane, t) : null
  // A quote followed back to this answer: lit a moment, and shown.
  readonly property bool lit: !mine && !!t.at && page.litPassage === t.at + "|" + turn.pane
  onLitChanged: if (lit && flick) later.call(function () {
    var y = turn.mapToItem(flick.contentItem, 0, 0).y
    flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, y - page.sp(12)))
  })
  // Of a split answer, the part that has the words followed back (the
  // first, when none has them whole).
  readonly property int litPart: {
    if (!turn.lit || !turn.split) return 0
    var ps = turn.split.parts
    for (var i = 0; i < ps.length; i++) if (page.plainWords(ps[i].text).indexOf(page.litQuote) >= 0) return i
    return 0
  }
  spacing: page.sp(2)

  // Said somewhere else: where, and when.
  Text {
    visible: turn.away
    width: parent.width
    textFormat: Text.PlainText
    elide: Text.ElideRight
    horizontalAlignment: turn.mine ? Text.AlignRight : Text.AlignLeft
    text: (turn.t.when || "") + (turn.t.place ? (turn.t.when ? ", " : "") + turn.t.place : "")
    color: page.faint
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.caption)
  }
  // What a message pointed at, as it was sent — clickable to jump straight to it.
  readonly property int bubbleWidth: words.bubbleWidth
  readonly property var refTarget: !turn.mine || turn.away ? null
    : turn.t.refs && turn.t.refs.length > 0 ? turn.t.refs[0]
    : turn.t.block ? ({ hash: turn.t.block }) : null
  TurnRef {
    page: turn.page
    alignTo: words.bubbleWidth
    clickable: !!turn.refTarget
    onClickedAt: function (i) {
      var r = turn.t.refs && turn.t.refs.length > 0 ? turn.t.refs[i] : turn.refTarget
      if (r) page.jumpToRef(r)
    }
    parts: !turn.mine || turn.away ? []
      : turn.t.refs && turn.t.refs.length > 0 ? turn.t.refs.map(function (r) { return page.sayChip(r) })
      : turn.t.block ? [page.blockHead(turn.t.block)] : []
  }
  ChatTurn {
    id: words
    visible: !turn.answers && !turn.split
    page: turn.page
    mine: turn.mine
    answerable: !turn.mine && !turn.away && !turn.t.error && (turn.t.text || "") !== ""
    pane: turn.pane
    at: String(turn.t.at || "")
    text: turn.t.error ? "could not answer: " + page.sayPlanError(turn.t.error)
      : turn.t.role === "agent" ? page.linkCitations(turn.t.text || "") : (turn.t.text || "")
    color: turn.t.error ? page.urgent : turn.away ? page.dim : page.foreground
    onLinkActivated: function (link) { turn.linkActivated(link) }
    onAnswer: function (passage) { page.addReply(turn.pane, passage, turn.t.at) }
    marks: !turn.mine && !turn.away ? page.passageMarks(turn.pane, turn.t.at) : []
    flick: turn.flick
    railRoom: turn.railRoom
    Rectangle {
      anchors.fill: parent
      anchors.margins: -page.sp(4)
      z: -1
      radius: Style.cornerRadius
      color: page.selectedFill
      visible: turn.lit
    }
  }
  // A failure's own words, small under the plain ones (2026-11-29): what
  // the model or its program said, for when the plain words are not enough.
  // Cut at 200 letters, a click shows the rest (2026-12-09).
  Text {
    id: errorSaid
    readonly property string whole: String(turn.t.error || "").replace(/\s+/g, " ")
    readonly property bool cut: whole.length > 200
    visible: !!turn.t.error && !/^(the model said|answer held back|Claude Code refused)/.test(page.sayPlanError(turn.t.error))
    width: parent.width
    wrapMode: Text.Wrap
    textFormat: Text.PlainText
    text: visible ? "it said: " + (turn.errorWhole || !cut ? whole : whole.slice(0, 200) + " …") : ""
    color: cut && errorArea.containsMouse && page.handOn ? page.dim : page.faint
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.caption)
    MouseArea {
      id: errorArea
      anchors.fill: parent
      enabled: errorSaid.cut
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: turn.errorWhole = !turn.errorWhole
      Tip { host: turn.page; shown: parent.containsMouse; text: turn.errorWhole ? "Shorter again" : "All it said" }
    }
  }
  // What to do with a turn that could not be answered: its message sent
  // again, or back in the box to change first; and what it said, copied
  // whole, for a bug report or a search.
  Row {
    visible: !!turn.t.error && !turn.away
    spacing: page.sp(14)
    Repeater {
      model: !turn.t.error ? [] : (turn.asked !== "" ? [{ say: "try again", act: "retry" }, { say: "back in the box", act: "back" }] : [])
        .concat([{ say: "copy what it said", act: "copy" }])
      Text {
        required property var modelData
        textFormat: Text.PlainText
        text: modelData.say
        color: failArea.containsMouse && page.handOn ? page.accent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        font.underline: failArea.containsMouse && page.handOn
        MouseArea {
          id: failArea
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (modelData.act === "retry") page.retryAsked(turn.pane, turn.asked)
            else if (modelData.act === "back") page.askedBack(turn.pane, turn.asked)
            else page.copyPlain(String(turn.t.error), "what it said")
          }
          Tip { host: turn.page; shown: parent.containsMouse
                text: modelData.act === "retry" ? "Send the same message again"
                  : modelData.act === "back" ? "Put the message back in the box, to change it first"
                  : "Copy the failure's own words, all of them" }
        }
      }
    }
  }
  // An answer to several replies (2026-11-18, design A2): what it says
  // first, then each part under a small bubble of the reply it answers —
  // the student's own words and the pill's number. Under the pointer, a
  // hint names the passage replied to, and the passage lights in the
  // answer it came from; nothing moves.
  ChatTurn {
    visible: !!turn.split && turn.split.intro !== ""
    page: turn.page
    answerable: true
    pane: turn.pane
    at: String(turn.t.at || "")
    text: turn.split ? page.linkCitations(turn.split.intro) : ""
    onLinkActivated: function (link) { turn.linkActivated(link) }
    onAnswer: function (passage) { page.addReply(turn.pane, passage, turn.t.at) }
    marks: turn.split ? page.passageMarks(turn.pane, turn.t.at) : []
  }
  Repeater {
    model: turn.split ? turn.split.parts : []
    Column {
      id: part
      required property var modelData
      required property int index
      width: turn.width
      spacing: page.sp(4)
      topPadding: part.index > 0 || (turn.split && turn.split.intro !== "") ? page.sp(8) : 0
      // The student's reply, quoted as a mail reply quotes (design C1,
      // 2026-11-18): no fill, so nothing in the student's colour stands on
      // the agent's side and it never reads as a message sent; their words
      // in italic, dim, behind a faint rule. Under the pointer only colours
      // change (the rule and the number in accent, the words in ink), and
      // the hint floats over the page: nothing moves.
      Item {
        id: echo
        visible: part.modelData.reply !== ""
        // Lit, and its words lit in the answer above (`hoverQuote`), only
        // while the hand is on the mouse (2026-11-25, the mouse pass).
        readonly property bool hot: echoArea.containsMouse && page.handOn
        onHotChanged: {
          if (hot) page.hoverQuote = { pane: turn.pane, quote: part.modelData.passage }
          else if (page.hoverQuote && page.hoverQuote.quote === part.modelData.passage) page.hoverQuote = null
        }
        width: Math.min(part.width, echoRow.implicitWidth + page.sp(12))
        height: echoRow.implicitHeight + page.sp(4)
        Rectangle {
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: page.sp(2)
          color: echo.hot ? page.accent : page.faint
        }
        Row {
          id: echoRow
          anchors.left: parent.left
          anchors.leftMargin: page.sp(10)
          anchors.verticalCenter: parent.verticalCenter
          spacing: page.sp(6)
          Rectangle {
            visible: part.modelData.n > 0
            anchors.top: parent.top
            anchors.topMargin: page.sp(2)
            width: Math.max(height, echoNum.implicitWidth + page.sp(8))
            height: echoNum.implicitHeight + page.sp(2)
            radius: height / 2
            color: echo.hot ? page.accent : page.dim
            Text {
              id: echoNum
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: String(part.modelData.n)
              color: page.background
              font.family: page.fontFamily
              font.pixelSize: Math.round(page.textSize * 0.68)
            }
          }
          Text {
            width: Math.min(implicitWidth, part.width - page.sp(48))
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
            text: part.modelData.reply
            color: echo.hot ? page.foreground : page.dim
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.italic: true
            font.pixelSize: Math.round(page.textSize * 0.85)
          }
        }
        MouseArea {
          id: echoArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.showPassage(turn.pane, part.modelData.passage)
        }
        Tip {
          host: turn.page
          shown: echoArea.containsMouse
          text: "you replied to: “" + part.modelData.passage + "”"
        }
      }
      ChatTurn {
        visible: part.modelData.text !== ""
        page: turn.page
        answerable: true
        pane: turn.pane
        at: String(turn.t.at || "")
        text: page.linkCitations(part.modelData.text)
        onLinkActivated: function (link) { turn.linkActivated(link) }
        onAnswer: function (passage) { page.addReply(turn.pane, passage, turn.t.at) }
        marks: page.passageMarks(turn.pane, turn.t.at)
        flick: turn.flick
        Rectangle {
          anchors.fill: parent
          anchors.margins: -page.sp(4)
          z: -1
          radius: Style.cornerRadius
          color: page.selectedFill
          visible: turn.lit && part.index === turn.litPart
        }
      }
    }
  }
  // Replies to passages: attached to the message, a pill each (its
  // number, the reply's start), over the message's own words. A click goes
  // back to the passage, lit in the answer it came from.
  Flow {
    visible: turn.answers
    width: turn.width
    layoutDirection: Qt.RightToLeft
    spacing: page.sp(6)
    Repeater {
      model: turn.answers ? turn.parts.filter(function (x) { return x.quote !== "" }) : []
      Rectangle {
        id: sentPill
        required property var modelData
        required property int index
        readonly property bool hot: sentArea.containsMouse && page.handOn
        width: Math.min(turn.width * 0.8, sentRow.implicitWidth + page.sp(16))
        height: sentRow.implicitHeight + page.sp(6)
        radius: Style.cornerRadius
        color: Util.alpha(page.accent, 0.10)
        border.width: 1
        border.color: sentPill.hot ? page.accent : Util.alpha(page.accent, 0.35)
        Row {
          id: sentRow
          anchors.left: parent.left
          anchors.leftMargin: page.sp(6)
          anchors.verticalCenter: parent.verticalCenter
          spacing: page.sp(6)
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(height, sentNum.implicitWidth + page.sp(8))
            height: sentNum.implicitHeight + page.sp(2)
            radius: height / 2
            color: page.dim
            Text {
              id: sentNum
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: String(sentPill.index + 1)
              color: page.background
              font.family: page.fontFamily
              font.pixelSize: Math.round(page.textSize * 0.68)
            }
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, turn.width * 0.8 - page.sp(48))
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: "↩ " + sentPill.modelData.text
            color: turn.away ? page.dim : page.foreground
            font.family: page.fontFamily
            font.styleName: page.fontStyle
            font.pixelSize: Math.round(page.textSize * 0.82)
          }
        }
        MouseArea {
          id: sentArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.showPassage(turn.pane, sentPill.modelData.quote)
        }
        Tip {
          host: turn.page
          shown: sentArea.containsMouse
          text: "“" + sentPill.modelData.quote + "” → " + sentPill.modelData.text + "  ·  click: its passage"
        }
      }
    }
  }
  // The message's own words, under its replies.
  Repeater {
    model: turn.answers ? turn.parts.filter(function (x) { return x.quote === "" && x.text !== "" }) : []
    ChatTurn {
      required property var modelData
      width: turn.width
      page: turn.page
      mine: true
      text: modelData.text
      color: turn.away ? page.dim : page.foreground
    }
  }
  // How a talk about a proposal ended, said under the answer.
  Text {
    visible: text !== ""
    textFormat: Text.PlainText
    text: turn.t.role !== "agent" ? ""
      : turn.t.settled === "accept" ? "◇ settled: accepted" : turn.t.settled === "decline" ? "◇ settled: declined"
      : turn.t.revised ? "◇ revised the proposal" : ""
    color: page.faint
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.caption)
  }
  // What it looked up to answer (slice 5: searched, read, a course's
  // document, privacy withhold counts), what it filed, and a quiet "saw" link
  // to open the exact payload file read-only inside Longhand.
  readonly property string answerText: turn.t.role === "agent" && !turn.away && !turn.t.error ? String(turn.t.text || "").trim() : ""
  Flow {
    readonly property string fetchedText: turn.t.role === "agent" && !turn.away ? page.sayFetched(turn.t) : ""
    readonly property string payloadPath: turn.t.role === "agent" && !turn.away && typeof turn.t.payload === "string" ? turn.t.payload : ""
    // Only where the line is anyway (its "what it saw"): an answer without
    // one is copied by its key, or selected.
    visible: fetchedText !== "" || payloadPath !== ""
    width: parent.width
    spacing: 0
    Text {
      visible: parent.fetchedText !== ""
      width: Math.min(implicitWidth, parent.width)
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: parent.fetchedText + (parent.payloadPath !== "" ? " · " : "")
      color: page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
    }
    // "what it saw" (2026-12-09: "saw", faint, was easy to miss, and it
    // is how the person checks what was sent): a step brighter than the
    // words before it, and plain about what it is.
    Text {
      visible: parent.payloadPath !== ""
      textFormat: Text.PlainText
      text: "what it saw"
      color: sawArea.containsMouse && page.handOn ? page.accent : page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
      font.underline: sawArea.containsMouse && page.handOn
      MouseArea {
        id: sawArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: page.openFile(parent.parent.payloadPath, true)
        Tip { host: turn.page; shown: parent.containsMouse; text: "Exactly what was sent to the model for this answer, as logged (read-only)" }
      }
    }
    // Copy the answer, or its code, as written: under the hand only, its
    // room kept so nothing moves as the hand comes and goes.
    Repeater {
      model: turn.answerText !== "" ? [{ say: "copy", what: turn.answerText, said: "the answer" }]
        .concat(turn.code !== "" ? [{ say: "copy code", what: turn.code, said: "its code" }] : []) : []
      Text {
        required property var modelData
        textFormat: Text.PlainText
        leftPadding: page.sp(12)
        text: modelData.say
        opacity: turn.handHere ? 1 : 0
        color: copyArea.containsMouse && page.handOn ? page.accent : page.faint
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.caption)
        font.underline: copyArea.containsMouse && page.handOn
        MouseArea {
          id: copyArea
          anchors.fill: parent
          enabled: turn.handHere
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { page.copyPlain(modelData.what, modelData.said); page.used("copy-answer", modelData.say === "copy" ? "click" : "code") }
          Tip { host: turn.page; act: "chatCopyLast"; shown: parent.containsMouse
                text: modelData.say === "copy" ? page.tip("Copy the answer, as written (markdown); the last one", "chatCopyLast") : "Copy the code in it" }
        }
      }
    }
  }
  // A document it filed because the student asked: one click puts it back.
  Repeater {
    model: turn.t.role === "agent" && !turn.away ? (turn.t.filed || []).filter(function (f) { return f.id !== undefined }) : []
    Text {
      required property var modelData
      readonly property bool back: !!page.unfiled[modelData.id]
      textFormat: Text.PlainText
      text: back ? "put back: “" + String(modelData.name).replace(/\.pdf$/i, "") + "”"
        : "put “" + String(modelData.name).replace(/\.pdf$/i, "") + "” back"
      color: backArea.containsMouse && page.handOn && !back ? page.accent : page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
      font.underline: backArea.containsMouse && page.handOn && !back
      MouseArea {
        id: backArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: !parent.back
        cursorShape: Qt.PointingHandCursor
        onClicked: page.unfile(modelData.id)
      }
    }
  }
  // A document it made or changed in the task's card (agent/shelf.py): its
  // name, its version, how many lines came and went; a click reads it there.
  Repeater {
    model: turn.t.role === "agent" && !turn.away ? (turn.t.made || []) : []
    Text {
      required property var modelData
      width: turn.width
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: "◇ " + (modelData.new ? "made" : "changed") + " “" + modelData.title + "”"
        + (modelData.scope === "series" ? " for the series" : "")
        + (modelData.new ? "" : "  ·  version " + modelData.n + "  ·  +" + modelData.added + " −" + modelData.removed)
      color: madeArea.containsMouse && page.handOn && page.cardOpen ? page.accent : page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
      font.underline: madeArea.containsMouse && page.handOn && page.cardOpen
      MouseArea {
        id: madeArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: page.cardOpen
        cursorShape: Qt.PointingHandCursor
        onClicked: page.openCardDoc(modelData.rel, 0)
      }
    }
  }
  // A link it added in the task's card (2026-12-03): kept in the card,
  // listed there under Links; a click opens it, as ◇ made does.
  Repeater {
    model: turn.t.role === "agent" && !turn.away ? (turn.t.linked || []).filter(function (x) { return x.new }) : []
    Text {
      required property var modelData
      readonly property bool canOpen: !!modelData.to && page.cardOpen
      width: turn.width
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: "◇ linked “" + modelData.say + "”" + (modelData.scope === "series" ? " for the series" : "")
      color: linkedArea.containsMouse && page.handOn && canOpen ? page.accent : page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.caption)
      font.underline: linkedArea.containsMouse && page.handOn && canOpen
      MouseArea {
        id: linkedArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: parent.canOpen
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          var to = String(modelData.to || "")
          var web = /^[a-z][a-z0-9+.-]*:\/\//i.test(to)
          page.cardOpenItem({ kind: "link", link: { kind: web ? "md" : "wiki", target: web ? "" : to, heading: "", url: web ? to : "" }, date: "" })
        }
      }
    }
  }
  // What it proposed that local code did not offer: said, so a reply
  // pointing at a card that is not there is not the last word.
  Text {
    visible: turn.t.role === "agent" && (turn.t.unoffered || []).length > 0
    width: parent.width
    textFormat: Text.PlainText
    wrapMode: Text.WordWrap
    text: "◇ left out: " + page.sayLeftOut(turn.t.unoffered)
    color: page.faint
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.caption)
  }
}
