import QtQuick
import qs.Commons
import "Days.js" as Days

// Moved out of Page.qml on 2026-12-09 (the split of the page into its
// parts): the note's header line over the sheet: the seal at its centre,
// Back and the fold on its left, the date or the name of what is shown,
// and on its right the agent's word, a reply waiting, the private and
// pin words, the zoom, the saved dot. `page` is the page.
Item {
  id: header
  required property Item page
  readonly property alias sealItem: seal         // the page's, for the dashboard and the tests
  anchors.top: parent.top
  anchors.left: parent.left
  anchors.right: parent.right
  height: dateText.implicitHeight

  // The seal: Longhand's own mark, at the header's centre, and the
  // way between home and the dashboard (2026-12-02; the door to the
  // day conversation from 2026-10-21, the sidebar's before that).
  // Quiet until pointed at; on the dashboard it stands in the same
  // place, lit, the way back (Dashboard.qml). It identifies
  // Longhand and moves between the two, nothing else: never a sign
  // that the agent answered or that something waits
  // (docs/brand/README.md).
  LogoMark {
    id: seal
    objectName: "seal"
    visible: !page.inSetup && !(page.setupSheet && page.setupSheet.visible)     // the sheet has its own, over its name
    // In the pad it follows the short date, leaving the right side its
    // room for "window" beside the statuses (2026-12-10). Placed by x, not
    // by swapping anchors: with left and horizontalCenter both set for a
    // moment as the pad opened, the anchors stretched it and its width
    // binding was lost — a huge seal in the middle (Pedro's screenshot).
    x: page.pad ? (backToday.visible ? backToday.x + backToday.width : dateText.x + dateText.width) + page.sp(14)
                : Math.round((parent.width - width) / 2)
    anchors.verticalCenter: dateText.verticalCenter
    width: Math.round(dateText.implicitHeight * 1.05)
    height: width
    color: sealArea.containsMouse && page.handOn ? page.accent : page.faint
    Behavior on color { ColorAnimation { duration: 240 } }
    // Back from the dashboard: a fifth of a turn the other way, one
    // lobe, so it ends in its own shape (Dashboard.qml, dashSeal).
    NumberAnimation on rotation { id: sealTurn; running: false; from: 72; to: 0; duration: Style.duration(320); easing.type: Easing.OutCubic }
    Connections {
      target: page
      function onDashOpenChanged() { if (!page.dashOpen) sealTurn.restart() }
    }
    MouseArea {
      id: sealArea
      anchors.fill: parent
      anchors.margins: -page.sp(6)
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: page.sealClicked()
      Tip {
        host: page
        act: "pane2"
        shown: parent.containsMouse
        text: page.tip("The dashboard: your tasks, the week and the board", "pane2")
      }
    }
  }
  KeyBadge {
    host: page
    act: "pane2"
    words: "dashboard"
    place: !page.inSetup
    anchors.top: seal.bottom
    anchors.topMargin: page.sp(6)
    anchors.horizontalCenter: seal.horizontalCenter
  }

  // The panes' doors at the two ends of the line (2026-12-02, the
  // folds study, C′): each on the side its pane opens, so it says
  // what it does without a word. The date still opens the
  // sidebar too; the seal is the dashboard's (sealClicked).
  PaneIcon {
    id: sideDoor
    page: header.page
    side: "left"
    // Not in the pad (2026-12-10): there "window" is the one door to the
    // panes, and the header's room goes to it and the date.
    visible: !page.inSetup && !page.pad
    open: page.sidebarOpen
    act: "sidebar"
    anchors.left: parent.left
    anchors.verticalCenter: dateText.verticalCenter
    tip: page.tips([[page.sidebarOpen ? "Close the sidebar" : "The sidebar: calendar, projects, keys and settings", "sidebar"],
                    ["Go there; in it, close it", "pane1"], ["Time ↔ Files", "sideSpace"]])
    onClicked: page.sideDoorClicked()
  }
  PaneIcon {
    id: agentDoor
    page: header.page
    side: "right"
    visible: !page.inSetup && !page.pad
    open: page.rightView !== ""
    act: "day"
    anchors.right: parent.right
    anchors.verticalCenter: dateText.verticalCenter
    // Both of the pane's keys, so the pair is remembered (2026-10-27).
    tip: page.tips([[page.rightView !== "" ? "Close the agent's pane" : "The agent's pane: the day's chat", "day"],
                    ["Go there; in it, close it", "pane3"], ["The day's chat ↔ this one", "roomSwap"]])
    onClicked: { if (!page.inSetup) { page.used("agent-door"); page.toggleRight() } }
  }
  KeyBadge {
    host: page
    act: "day"
    words: "agent"
    place: agentDoor.visible
    anchors.top: agentDoor.bottom
    anchors.topMargin: page.sp(6)
    anchors.right: agentDoor.right
  }

  // The way back, said (2026-12-06, Pedro's pick 3A): after a jump,
  // where Back goes and its key, at the line's start; a click goes
  // back, hovering names the places before it. The keys were there
  // since 2026-10-28 but nothing on screen said so.
  Rectangle {
    id: backChip
    objectName: "backChip"
    visible: page.backStack.length > 0 && page.status === "" && !page.inSetup
    anchors.left: sideDoor.visible ? sideDoor.right : parent.left
    anchors.leftMargin: sideDoor.visible ? page.sp(10) : 0
    anchors.verticalCenter: dateText.verticalCenter
    width: visible ? backRow.implicitWidth + page.sp(14) : 0
    height: backRow.implicitHeight + page.sp(6)
    radius: Style.cornerRadius
    color: backArea.containsMouse && page.handOn ? page.hoverFill : Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.06)
    Row {
      id: backRow
      anchors.centerIn: parent
      spacing: page.sp(7)
      // Short of room before the seal (2026-12-07, Pedro: "elements
      // on top of each other"), it gives way first, the date keeping
      // its own.
      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, page.sp(220), Math.max(page.sp(40),
          seal.x - page.sp(18) - backChip.x - page.sp(14) - backRow.spacing - backKeys.width - page.sp(10)
          - Math.min(dateText.implicitWidth, page.sp(110)) - (backToday.visible ? page.sp(60) : 0)))
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: "‹ " + (page.backIsToday ? "today" : page.backLabel)
        color: backArea.containsMouse && page.handOn ? page.accent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      KeyCaps {
        id: backKeys
        anchors.verticalCenter: parent.verticalCenter
        page: header.page
        key: page.keyName("linkBack")
        size: Math.round(page.fs(Style.font.caption) * 0.92)
      }
    }
    MouseArea {
      id: backArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: { page.used("link", "back-chip"); page.goBack(-1) }
      Tip {
        host: page
        shown: parent.containsMouse
        text: {
          var st = page.backStack, lines = [["Back to " + page.backLabel, "linkBack"]]
          for (var i = st.length - 2; i >= Math.max(0, st.length - 5); i--) lines.push(["then " + page.placeLabel(st[i]), ""])
          if (page.foreStack.length > 0) lines.push(["On again: " + page.placeLabel(page.foreStack[page.foreStack.length - 1]), "linkForward"])
          return page.tips(lines)
        }
      }
    }
  }

  // Two at a time (laptop): the sheet folded away, said, a click
  // or its key away.
  Rectangle {
    id: foldChip
    objectName: "foldChip"
    // Not under the tabs, which name it already.
    visible: !!page.besidePlace && page.besidePlace.alone && !page.besidePlace.tabs && !page.besideSheetRef.front && page.status === ""
    anchors.right: headerRight.left
    anchors.rightMargin: page.sp(12)
    anchors.verticalCenter: dateText.verticalCenter
    width: visible ? foldRow.implicitWidth + page.sp(14) : 0
    height: foldRow.implicitHeight + page.sp(6)
    radius: Style.cornerRadius
    color: foldArea.containsMouse && page.handOn ? page.hoverFill : Qt.rgba(page.foreground.r, page.foreground.g, page.foreground.b, 0.06)
    Row {
      id: foldRow
      anchors.centerIn: parent
      spacing: page.sp(7)
      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, page.sp(130))
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: (page.beside ? page.beside.name : "") + " ›"
        color: foldArea.containsMouse && page.handOn ? page.accent : page.dim
        font.family: page.fontFamily
        font.styleName: page.fontStyle
        font.pixelSize: page.fs(Style.font.bodySmall)
      }
      KeyCaps {
        anchors.verticalCenter: parent.verticalCenter
        page: header.page
        key: page.keyName("paneRight")
        size: Math.round(page.fs(Style.font.caption) * 0.92)
      }
    }
    MouseArea {
      id: foldArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: page.besideSheetRef.takeKeys()
    }
  }
  Text {
    id: dateText
    objectName: "dateText"
    // The status line takes the date's place while it speaks; under
    // the tabs, which name the note, it is not said twice.
    opacity: page.status === "" && !page.tabsBar ? 1 : 0
    anchors.left: backChip.visible ? backChip.right : sideDoor.visible ? sideDoor.right : parent.left
    anchors.leftMargin: backChip.visible || sideDoor.visible ? page.sp(10) : 0
    // A file's name can be long: it stops short of the seal, leaving
    // room for the way back (2026-10-27).
    width: page.pad ? Math.min(implicitWidth, page.sp(170)) : Math.min(implicitWidth, Math.max(Math.min(page.sp(80), seal.x - x - page.sp(18)),
      seal.x - x - page.sp(36) - (backToday.visible ? backToday.implicitWidth : 0)))
    elide: Text.ElideRight
    textFormat: Text.PlainText
    // In the pad, where half a 430 px header is little room, a day is
    // said short: "Thu 10 Dec" (2026-12-10).
    text: (page.pad && page.dayNote && page.noteService.configured ? Days.shortLabel(page.noteService.noteDate, page.noteService.dailyFormat()) : page.noteLabel)
      + (page.noteService.readOnly ? " · the agent's, to read" : "")
    color: dateArea.containsMouse && page.handOn ? page.accent : page.sidebarOpen ? page.foreground : page.noteService.isToday ? page.dim : page.foreground
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.bodySmall)
    // The door to the sidebar: the calendar, the projects, keys and settings.
    KeyBadge {
      host: page
      act: "sidebar"
      words: "sidebar"
      place: !page.inSetup
      anchors.top: parent.bottom
      anchors.topMargin: page.sp(6)
      anchors.horizontalCenter: parent.horizontalCenter
    }
    MouseArea {
      id: dateArea
      anchors.fill: parent
      // Wider than the word, so it is easy to hit (2026-11-25, the mouse pass).
      anchors.topMargin: -page.sp(5); anchors.bottomMargin: -page.sp(5)
      anchors.leftMargin: -page.sp(3); anchors.rightMargin: -page.sp(3)
      // Only while the date is shown: under the tabs it was an unseen
      // place to click (2026-12-09, the review).
      enabled: dateText.opacity > 0
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: page.dateClicked()
      Tip {
        host: page
        act: "sidebar"
        shown: parent.containsMouse
        text: page.tips([[page.sidebarOpen ? "Close the sidebar" : "The sidebar: calendar, projects, keys and settings", "sidebar"],
                         ["Go there; in it, close it", "pane1"], ["Time ↔ Files", "sideSpace"]])
      }
    }
  }

  // On another day: the way back to today.
  Text {
    id: backToday
    objectName: "backToday"
    visible: (page.pdfShown || !page.noteService.isToday && (page.noteService.noteDate !== "" || page.noteService.filePath !== "")) && page.status === ""
      && !(backChip.visible && page.backIsToday)
    anchors.left: dateText.right
    anchors.leftMargin: page.sp(12)
    anchors.verticalCenter: dateText.verticalCenter
    width: page.pad ? implicitWidth : Math.max(0, Math.min(implicitWidth, seal.x - page.sp(18) - x))
    elide: Text.ElideRight
    textFormat: Text.PlainText
    // Short of room (a long file name, a narrow window), the name
    // keeps its room and the way back says only "today".
    readonly property string full: page.pdfShown || !page.dayNote ? "back to today"
      : page.beforeHorizon ? "back to today · before the agent's horizon"
      : page.agentDay ? "back to today" : "back to today · agent off for this note"
    TextMetrics { id: backFull; font: backToday.font; text: backToday.full }
    text: !page.pad && seal.x - dateText.x - page.sp(36) - dateText.implicitWidth >= backFull.width ? full : "today"
    color: todayArea.containsMouse && page.handOn ? page.accent : page.faint
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.bodySmall)
    KeyBadge {
      host: page
      act: "today"
      anchors.top: parent.bottom
      anchors.topMargin: page.sp(6)
      anchors.horizontalCenter: parent.horizontalCenter
    }
    MouseArea {
      id: todayArea
      anchors.fill: parent
      // Wider than the word, so it is easy to hit (2026-11-25, the mouse pass).
      anchors.topMargin: -page.sp(5); anchors.bottomMargin: -page.sp(5)
      anchors.leftMargin: -page.sp(3); anchors.rightMargin: -page.sp(3)
      cursorShape: Qt.PointingHandCursor
      hoverEnabled: true
      onClicked: page.goToday()
      Tip {
        host: page
        act: "today"
        shown: parent.containsMouse
        text: page.tips([["Today's note", "today"], ["The day before, with a note", "dayPrev"], ["The day after", "dayNext"]])
      }
    }
  }

  // The status line: what the page says in passing, in the date's
  // place for the moment it speaks, in the accent so it is seen,
  // and cut short rather than wrapped (the whole of it on hover).
  Text {
    id: statusText
    // With tabs it speaks at the tab bar's end (2026-12-07, the
    // review: it took the date's place and the seal cut it).
    visible: page.status !== "" && !page.tabsBar
    anchors.left: dateText.left
    anchors.right: seal.left
    anchors.rightMargin: page.sp(16)
    anchors.verticalCenter: dateText.verticalCenter
    textFormat: Text.PlainText
    elide: Text.ElideRight
    text: page.status
    color: page.accent
    font.family: page.fontFamily
    font.styleName: page.fontStyle
    font.pixelSize: page.fs(Style.font.bodySmall)
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.NoButton
      Tip { host: page; shown: parent.containsMouse && statusText.truncated; text: page.status }
    }
  }

  // The header's right side (2026-11-26, the header pass): one rule
  // for all of it, on Omarchy and on Windows alike.
  // - A word is a thing to click: faint at rest, the accent under the
  //   hand, the foreground while what it turns on is on. A click does
  //   what its key does, and the keys land where the key leaves them.
  // - A status shows only while it says something (the agent
  //   thinking, a reply waiting), after a hairline; the saved dot is
  //   the one quiet thing always there while a note can be written.
  // - What has no room goes, in one order: the shape, then the note's
  //   chat. (The block's "chat" went on 2026-12-02: one word that
  //   said little, beside Ctrl+Enter and the badge Ctrl held shows.)
  //   The privacy word, a status and the saved dot never go. Nothing
  //   is cut off, so the key badges under the words show.
  Row {
    id: headerRight
    objectName: "headerRight"   // read by tests/page (headerWords)
    readonly property real room: Math.max(0, parent.width - (seal.x + seal.width) - page.sp(16)
                                          - (agentDoor.visible ? agentDoor.width + gap : 0))
    // The note's own words: not while a PDF or the export stands
    // in the middle, where a click would reach the hidden note.
    readonly property bool noteHere: !page.pdfShown && !page.exportOpen
    readonly property real gap: page.sp(10)
    // Measured, not guessed: whatever the face, the zoom or the scale.
    readonly property real kept: (zoomWord.visible ? zoomWord.implicitWidth + gap : 0)
      + (horizonMark.visible ? horizonMark.implicitWidth + gap : 0)
      + (privateWord.visible ? privateWord.implicitWidth + gap : 0)
      + (pdfPrivate.visible ? pdfPrivate.implicitWidth + gap : 0)
      + (agentStatus.visible ? agentStatus.implicitWidth + 1 + 2 * gap : 0)
      + (savedDot.visible ? savedDot.width : 0)
    // Not in the pad, which holds the note alone (2026-12-10): there
    // "window" is the way to everything else, and it gets the room.
    readonly property bool askWanted: page.noteAskable && noteHere && !page.pad
    // The note's chat says its words whole, or goes: "chat" alone
    // said little (2026-12-02).
    readonly property bool askFits: askWanted && kept + noteAskFull.width + gap <= room
    readonly property real asked: askFits ? noteAskFull.width + gap : 0
    readonly property bool pinFits: !page.alongside && kept + asked + pinWord.implicitWidth + gap <= room
    // The switcher's door gives way first.
    readonly property bool findFits: !page.pad && kept + asked + (pinFits ? pinWord.implicitWidth + gap : 0) + findDoor.implicitWidth + gap <= room
    anchors.right: agentDoor.visible ? agentDoor.left : parent.right
    anchors.rightMargin: agentDoor.visible ? gap : 0
    anchors.verticalCenter: parent.verticalCenter
    spacing: gap

    Text {
      id: zoomWord
      visible: page.zoomHintRef.running
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: Math.round(page.zoom * 100) + "%"
      color: page.dim
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
    }

    // The switcher's door, faint (2026-12-09, the review: Ctrl+O was
    // found only in the keys sheet). The glyph is the sidebar find's.
    Text {
      id: findDoor
      objectName: "findDoor"
      readonly property string winIcons: {
        var f = Qt.fontFamilies()
        return f.indexOf("Segoe Fluent Icons") >= 0 ? "Segoe Fluent Icons"
          : f.indexOf("Segoe MDL2 Assets") >= 0 ? "Segoe MDL2 Assets" : ""
      }
      visible: headerRight.findFits
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: winIcons !== "" ? "\ue721" : page.onMac ? "\u2315" : "\uf002"
      color: findArea.containsMouse && page.handOn ? page.accent : page.faint
      font.family: winIcons !== "" ? winIcons : page.onMac ? "Apple Symbols" : Style.font.family
      font.pixelSize: Math.round(page.fs(Style.font.bodySmall) * 0.95)
      MouseArea {
        id: findArea
        anchors.fill: parent
        anchors.margins: -page.sp(5)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: page.toggleSwitcher()
        Tip { host: page; act: "switcher"; shown: parent.containsMouse; text: page.tip("Find anything: projects, notes, papers, views; ? searches every note", "switcher") }
      }
    }

    // On the overlay, "window": keep this sheet as a window beside
    // your work (F11 or a click). Until 2026-11-27 it was "pin", lit
    // in the window and dim on the overlay — the reverse of what pin
    // means everywhere else, and gone from the header exactly when
    // the window was tiled narrow (the shape pass).
    Text {
      id: pinWord
      visible: headerRight.pinFits
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "window"
      color: pinArea.containsMouse && page.handOn ? page.accent : page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
      Behavior on color { ColorAnimation { duration: 240 } }
      KeyBadge {
        host: page
        act: "pin"
        anchors.top: parent.bottom
        anchors.topMargin: page.sp(6)
        anchors.horizontalCenter: parent.horizontalCenter
      }
      MouseArea {
        id: pinArea
        anchors.fill: parent
        // Wider than the word, so it is easy to hit (2026-11-25, the mouse pass).
        anchors.topMargin: -page.sp(5); anchors.bottomMargin: -page.sp(5)
        anchors.leftMargin: -page.sp(3); anchors.rightMargin: -page.sp(3)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: page.togglePin()
        Tip { host: page; act: "pin"; shown: parent.containsMouse; text: page.tip("The whole of Longhand as a window: the sidebar, the chat, the dashboard", "pin") }
      }
    }

    // A day before the horizon says so where "private" would be: a
    // grey lock, since it is the rule and not a choice. Its tip
    // says which day the horizon is, and where it is moved.
    // An Item round a Row, its hover beside the Row and not in it: a
    // child sized from the Row it is laid out in polishes forever.
    Item {
      id: horizonMark
      visible: page.dayNote && page.beforeHorizon && headerRight.noteHere
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: horizonRow.implicitWidth
      implicitHeight: horizonRow.implicitHeight
      Row {
        id: horizonRow
        spacing: page.sp(6)
        LockMark { anchors.verticalCenter: parent.verticalCenter; width: page.sp(10); color: page.dim }
        Text {
          textFormat: Text.PlainText
          text: "before the horizon"
          color: page.dim
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
      }
      // A click opens Settings on it (2026-12-09: the hint named a place
      // Settings did not open on).
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: page.openSettingsAt("search")
        Tip {
          host: page
          shown: parent.containsMouse
          text: page.tips([["The agent sees daily notes from " + page.sayHorizon(page.horizonData ? page.horizonData.horizon : "") + " on", ""],
                           ["Settings → The agent → What it may search moves it", "settings"]])
        }
      }
    }

    // Private: the one place that says whether the agent can see
    // this note, and the one control that changes it. Always in
    // sight, because a guarantee you cannot see is not one
    // (2026-10-15). When it is on, the block's chat and the agent's
    // status are not dimmed but gone — there is nothing to offer.
    // The lock and the word are one thing to hover and click.
    Item {
      id: privateWord
      visible: page.agentDay && !page.beforeHorizon && headerRight.noteHere
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: privateRow.implicitWidth
      implicitHeight: privateRow.implicitHeight
      Row {
        id: privateRow
        spacing: page.sp(6)
        LockMark {
          visible: page.noteService.notePrivate
          anchors.verticalCenter: parent.verticalCenter
          width: page.sp(10)
          color: page.magenta
        }
        Text {
          id: privateText
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "private"
          color: privateArea.containsMouse && page.handOn ? page.accent : page.noteService.notePrivate ? page.foreground : page.faint
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
          Behavior on color { ColorAnimation { duration: 240 } }
          // A row below the pin's, so the two never touch.
          KeyBadge {
            host: page
            act: "private"
            anchors.top: parent.bottom
            anchors.topMargin: page.sp(6) + height + page.sp(4)
            anchors.horizontalCenter: parent.horizontalCenter
          }
        }
      }
      MouseArea {
        id: privateArea
        anchors.fill: parent
        // Wider than the words, so it is easy to hit (2026-11-25, the mouse pass).
        anchors.topMargin: -page.sp(5); anchors.bottomMargin: -page.sp(5)
        anchors.leftMargin: -page.sp(3); anchors.rightMargin: -page.sp(3)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { page.togglePrivate(); page.editorItem.focusNote() }
        Tip {
          host: page
          act: "private"
          shown: parent.containsMouse
          text: page.tip(page.noteService.notePrivate ? "Let the agent see this note again" : "Make this note private: the agent sees nothing", "private")
        }
      }
    }

    // A private PDF says so, as a private note does; it is the
    // PDF's own mark, not a switch here.
    Item {
      id: pdfPrivate
      visible: page.pdfShown && !page.exportOpen && !!(page.pdfPane && page.pdfPane.read && page.pdfPane.read.private)
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: pdfPrivateRow.implicitWidth
      implicitHeight: pdfPrivateRow.implicitHeight
      Row {
        id: pdfPrivateRow
        spacing: page.sp(6)
        LockMark { anchors.verticalCenter: parent.verticalCenter; width: page.sp(10); color: page.magenta }
        Text {
          textFormat: Text.PlainText
          text: "private"
          color: page.dim
          font.family: page.fontFamily
          font.styleName: page.fontStyle
          font.pixelSize: page.fs(Style.font.bodySmall)
        }
      }
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        Tip { host: page; shown: parent.containsMouse; text: page.tip("Private: this PDF is never given to the agent", "") }
      }
    }

    // Chat about this note: a note from Files, or a day before the
    // horizon when Settings allows it, as a chip in the one chat
    // (2026-12-01; until then the note's own conversation, and a
    // private note had one too).
    Text {
      id: noteAsk
      visible: headerRight.askFits
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      readonly property bool attached: page.dayShown && !page.noteRoom && page.dayChips.some(function (r) { return r && r.file && r.file === page.noteRel })
      readonly property string full: "chat about this note"
      TextMetrics { id: noteAskFull; font: noteAsk.font; text: noteAsk.full }
      text: full
      color: noteAskArea.containsMouse && page.handOn ? page.accent : attached ? page.foreground : page.faint
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
      Behavior on color { ColorAnimation { duration: 240 } }
      // Ctrl+Shift+Enter opens this chat in a note from Files only:
      // on a day it opens the day's. A key it does not have is not
      // named on it.
      KeyBadge {
        host: page
        act: "dayChat"
        place: !page.dayNote
        anchors.top: parent.bottom
        anchors.topMargin: page.sp(6)
        anchors.horizontalCenter: parent.horizontalCenter
      }
      MouseArea {
        id: noteAskArea
        anchors.fill: parent
        // Wider than the word, so it is easy to hit (2026-11-25, the mouse pass).
        anchors.topMargin: -page.sp(5); anchors.bottomMargin: -page.sp(5)
        anchors.leftMargin: -page.sp(3); anchors.rightMargin: -page.sp(3)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: noteAsk.attached ? page.closeDay() : page.chatAboutNote()
        Tip {
          host: page
          act: page.dayNote ? "" : "dayChat"
          shown: parent.containsMouse
          text: page.tip("Chat about this note: it goes with your next message, as a chip", page.dayNote ? "" : "dayChat")
        }
      }
    }

    // A hairline between the words to click and the agent's status.
    Rectangle {
      visible: agentStatus.visible && (pinWord.visible || privateWord.visible || horizonMark.visible || noteAsk.visible)
      anchors.verticalCenter: parent.verticalCenter
      width: 1
      height: page.sp(10)
      color: Util.alpha(page.foreground, 0.18)
    }

    // The agent's status, while it has one: thinking (the
    // foreground), or a reply waiting in this note (the accent — a
    // click opens it, as the block's gutter bar does). At rest it is
    // not shown: the agent's door already says it can be asked.
    Text {
      id: agentStatus
      visible: headerRight.noteHere && (page.replyWaiting || page.working)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: page.replyWaiting ? "a reply" : "thinking"
      color: page.replyWaiting ? page.accent : page.foreground
      font.family: page.fontFamily
      font.styleName: page.fontStyle
      font.pixelSize: page.fs(Style.font.bodySmall)
      Behavior on color { ColorAnimation { duration: 240 } }
      MouseArea {
        anchors.fill: parent
        anchors.topMargin: -page.sp(5); anchors.bottomMargin: -page.sp(5)
        anchors.leftMargin: -page.sp(3); anchors.rightMargin: -page.sp(3)
        hoverEnabled: true
        cursorShape: page.replyWaiting ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (page.replyWaiting) page.openUnread()
        Tip {
          host: page
          act: page.replyWaiting ? "openReply" : ""
          shown: parent.containsMouse
          text: page.replyWaiting ? page.tips([["A reply is waiting in this note: open it", "openReply"], ["The agent's pane", "pane3"]])
            : page.tips([["The agent is thinking; Esc in its chat stops it", ""], ["The agent's pane", "pane3"]])
        }
      }
    }

    // Saved / unsaved: a dot that brightens while a write is
    // pending and settles once it landed; urgent while a write
    // that never said it landed is being written again, or when
    // the note cannot be written. Only where a note can be
    // written — or something is wrong, which always shows. A click
    // saves now, as Ctrl+S does.
    Rectangle {
      id: savedDot
      readonly property bool urgent: page.problem !== "" || page.noteService.stalled
      visible: urgent || (page.noteService.ready && headerRight.noteHere && !page.noteService.readOnly)
      anchors.verticalCenter: parent.verticalCenter
      width: page.sp(6)
      height: width
      radius: width / 2
      color: urgent ? page.urgent : (savedArea.containsMouse && page.handOn ? page.accent : page.noteService.pending || page.noteService.saving ? page.foreground : page.faint)
      Behavior on color { ColorAnimation { duration: 180 } }
      MouseArea {
        id: savedArea
        anchors.fill: parent
        anchors.margins: -page.sp(6)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: page.saveNow()
        Tip {
          host: page
          act: "save"
          shown: parent.containsMouse
          text: page.tip(page.problem !== "" ? page.problem
            : page.noteService.stalled ? "Not saved yet: writing it again"
            : page.noteService.pending || page.noteService.saving ? "Saving" : "Saved", "save")
        }
      }
    }
  }
}
