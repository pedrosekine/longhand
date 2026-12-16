// Shortcuts — every key the page answers to, in one place.
//
// Each action says what it does, where it works and the keys it starts
// with. The keys sheet (Ctrl+/) draws this list and lets the student move
// any action to other keys; every handler in the page asks `hit(event, id)`
// instead of naming a key, so a change reaches the place the key is used.
// What the student changed is kept in ~/.config/longhand/keys.json,
// and only that: an action missing from the file has its own keys.
//
// A key is written the way it is shown, "Ctrl+Shift+P": modifiers in the
// order Ctrl, Alt, Shift, Super, then the key. A symbol carries no Shift,
// since the symbol already says it ("Ctrl+?", not "Ctrl+Shift+/"), which
// also makes a symbol the same key on every keyboard layout. "+" itself is
// "Plus".
//
// What is not here is the text field's own: arrows, selecting, the
// clipboard, Backspace, Enter for a new line. Those are listed in the sheet
// (`fixed`) so the whole picture is in one place, and they are reserved, so
// no action can be moved onto them and take typing away.
.pragma library

// On Windows and macOS the host stands in for the shell and Hyprland:
// what the sheet says of the system is said in that system's words there.
var onWindows = typeof Qt !== "undefined" && Qt.platform.os === "windows"
var onMac = typeof Qt !== "undefined" && Qt.platform.os === "osx"
// Qt's Ctrl in the system's words: Cmd on a Mac, where Qt calls Cmd Ctrl
// (so a click with Qt.ControlModifier is a Cmd+click there).
var ctrlName = onMac ? "Cmd" : "Ctrl"
function ctrlClick() { return ctrlName + "+click" }
// What keeps the six keys that reach the page from outside it, by name.
// On Linux without Omarchy the page says the desktop's (useDesktop).
var systemName = onWindows ? "Windows" : onMac ? "macOS" : "Hyprland"
// The Linux host's desktop (LONGHAND_DESKTOP: gnome, kde, sway, hyprland,
// other), told by Page.qml at its start; "" under Omarchy's shell.
var desktop = ""
function useDesktop(name) {
  desktop = name || ""
  if (desktop === "") return
  systemName = ({ gnome: "GNOME", kde: "KDE", sway: "Sway", hyprland: "Hyprland" })[desktop] || "your desktop"
  hostActions()
}

// Where Longhand is a program of its own (Windows, a Linux desktop without
// Omarchy: the host), closing its window leaves it running, by the clock or
// in the tray; on GNOME no tray icon shows without an extension, and only
// `longhand quit` in a terminal ended it (2026-12-09). Ctrl+Q quits it, as
// a desktop program quits. Not on a Mac, whose app menu has Cmd+Q already
// (macOwn), nor on Omarchy, where the page is the shell's.
function hostActions() {
  if (onMac || byId.quit) return
  var q = { id: "quit", group: "page", places: ["any"], keys: ["Ctrl+Q"],
            does: "Quit Longhand (closing the window leaves it running; the app menu starts it again)" }
  actions.push(q)
  byId.quit = q
  omarchyKeys.quit = q.keys.slice()
}

// Where an action works. "any" is everywhere in the page; the typing ones
// are where a bare letter has to stay a letter.
var places = {
  any: "everywhere",
  note: "in the note",
  mention: "while @ or # lists tags, or @ blocks, tasks, notes and papers in the day's box",
  cite: "while [@ lists the library's papers",
  peek: "in a peek (the card under a citation or link)",
  beside: "in the sheet beside the note",
  cue: "while a box's date lights up as it is typed",
  search: "in find (the note's, or a PDF's)",
  replace: "in find's replace box (the note's)",
  switcher: "in the switcher",
  dash: "in the dashboard",
  strip: "on the dashboard's course strip",
  card: "in a task's card",
  doc: "in a document of a task's card",
  calendar: "in the calendar",
  lists: "in the sidebar's lists",
  files: "in the files",
  pdf: "in a PDF",
  paper: "in a paper's marks (the agent's pane, beside a PDF)",
  export: "in the export",
  margin: "in the margin",
  chat: "in the chat's box",
  settings: "in settings",
  notebook: "in what the agent knows",
  autonomy: "in what the agent may do",
  folders: "in the folders the agent may search",
  checkin: "in the check-in",
  whatsnew: "in what's new",
  theme: "in Settings → Appearance → Theme",
  themeEdit: "in your own theme's colours (Settings → Appearance → Theme)",
  setup: "in the first run's questions, and the model's from Settings",
  problem: "while the page says your notes folder is not there",
  daytasks: "in the day's tasks (For today, above the note)"
}
// Settings is not one of them since it became a list (2026-10-28): its
// field types only while its own row is picked, and the list's keys wait
// until then (Page.qml, settingsKey).
var typing = { note: true, mention: true, cite: true, peek: true, cue: true, search: true, replace: true, chat: true, switcher: true, setup: true }

var groups = [
  { id: "page", title: "The page" },
  { id: "write", title: "Writing" },
  { id: "move", title: "Moving through the note" },
  { id: "agent", title: "The agent" },
  { id: "mention", title: "@ a project" },
  { id: "cite", title: "[@ a paper" },
  { id: "peek", title: "Peek and beside" },
  { id: "find", title: "Find" },
  { id: "switcher", title: "The switcher" },
  { id: "dash", title: "Dashboard" },
  { id: "calendar", title: "Calendar" },
  { id: "lists", title: "Deadlines, projects and sections in the sidebar" },
  { id: "files", title: "Files in the sidebar" },
  { id: "pdf", title: "A PDF" },
  { id: "paper", title: "A paper's marks and chat" },
  { id: "export", title: "Export as PDF, Word or Overleaf" },
  { id: "margin", title: "The margin" },
  { id: "settings", title: "Settings" },
  { id: "setup", title: "The first run" },
  { id: "typing", title: "Typing (the text field's own, not changeable)" },
  { id: "system", title: onWindows ? "Outside the page (anywhere in Windows)" : onMac ? "Outside the page (anywhere on macOS)" : "Outside the page (Hyprland)" }
]

// A key is global ("any") when it is about the page itself or where you
// are in it, never about the thing you are on: the zoom, these lists, the
// panes, the page's shape. Global keys are read before anything else,
// wherever the keyboard is (Page.qml, anywhereKey), so none of them may be
// a key a text field types or uses. Everything else works in its place.
// docs/navigation.md has the whole model.
var actions = [
  { id: "zoomIn", group: "page", places: ["any"], does: "Zoom in (or " + ctrlName + "+wheel up)", keys: ["Ctrl+=", "Ctrl+Plus"] },
  { id: "zoomOut", group: "page", places: ["any"], does: "Zoom out (or " + ctrlName + "+wheel down)", keys: ["Ctrl+-", "Ctrl+_"] },
  { id: "zoomReset", group: "page", places: ["any"], does: "Zoom back to 100%", keys: ["Ctrl+0"] },
  { id: "keys", group: "page", places: ["any"], does: "Show these keys", keys: ["Ctrl+/"] },
  // `?` where nothing is typed, as Gmail, Todoist and GitHub have it: in
  // every list of the page since 2026-11-25 (the keyboard pass), not only
  // the first five.
  { id: "keysHere", group: "page", places: ["dash", "lists", "files", "calendar", "pdf", "paper", "export", "margin", "settings", "notebook", "autonomy", "folders", "checkin", "whatsnew"], does: "Show these keys (where nothing is typed)", keys: ["?"] },
  { id: "settings", group: "page", places: ["any"], does: "Settings (the page, notes, calendars, the agent, keys, updates)", keys: ["Ctrl+,"] },
  // What is new in Longhand, and the update when one is out (2026-11-29,
  // WhatsNewSheet.qml): the line under the date's "what's new".
  { id: "whatsNew", group: "page", places: ["any"], does: "What's new in Longhand, and the update when one is out", keys: ["Ctrl+Shift+N"] },
  // The three panes, left to right, are the digits (2026-10-27, docs/
  // keys-proposal.md; the brackets were theirs from 2026-10-23, and need
  // AltGr on many layouts). A pane's number takes you there, opening it on
  // what it shows; pressed in it, it switches what it shows, each pane
  // holding two things. Opening and closing a side pane is its own key,
  // Notion's and Craft's for the sidebar and its Shift for the agent's
  // pane, as VS Code pairs its two sidebars. Alt+←/→ only move between the
  // panes that are open, as Super+arrows do between Hyprland's windows:
  // nothing opens or closes, save one (2026-10-25): Alt+→ in the note with
  // nothing to its right opens the block's own chat. A symbol carries no
  // Shift (above), so the agent's pane is written Ctrl+|. Ctrl+Alt+2 is
  // the dashboard straight, as Craft gives its views a modifier and a digit
  // (2026-10-30): it only shows, where Ctrl+2 flips.
  // Reaching a project from anywhere (plan.md item 19, 2026-11-17): the
  // switcher, Obsidian's quick switcher and Craft's quick open, reserved
  // for it in docs/keys-proposal.md; and a key per project, as a browser's
  // Alt+digit goes to its tab, numbered as the sidebar lists them (Hold
  // Ctrl shows the numbers on the projects).
  { id: "switcher", group: "page", places: ["any"], does: "Quick switcher: projects, notes, papers and views (? searches all notes)", keys: ["Ctrl+O"] },
  { id: "findAll", group: "page", places: ["any"], does: "Search across all notes (opens the switcher with ?)", keys: ["Ctrl+Shift+O"] },
  { id: "projectKey", group: "page", places: ["any"], does: "The sidebar's first, second… project, from anywhere", keys: ["Alt+1", "Alt+2", "Alt+3", "Alt+4", "Alt+5", "Alt+6", "Alt+7", "Alt+8", "Alt+9"] },
  // Pressed in its own pane, a pane's number closes it (2026-12-05, the
  // student's: the key that opened it closes it, with no depth to count);
  // what it shows is switched by its Ctrl+Alt, as Ctrl+Alt+2 is the
  // middle's other view. Ctrl+1 switched Time ↔ Files in the sidebar, and
  // Ctrl+3 the chats, until then.
  { id: "pane1", group: "page", places: ["any"], does: "The sidebar: go there, opening it; in it, close it", keys: ["Ctrl+1"] },
  { id: "sideSpace", group: "page", places: ["any"], does: "The sidebar's other space, Time ↔ Files (opening it)", keys: ["Ctrl+Alt+1"] },
  { id: "pane2", group: "page", places: ["any"], does: "The middle: go there; in it, the note ↔ the dashboard", keys: ["Ctrl+2"] },
  { id: "dashGo", group: "page", places: ["any"], does: "The dashboard, from anywhere (pressed on it, it stays)", keys: ["Ctrl+Alt+2"] },
  { id: "pane3", group: "page", places: ["any"], does: "The agent's pane: go there, opening it; in it, close it", keys: ["Ctrl+3"] },
  { id: "roomSwap", group: "page", places: ["any"], does: "The agent's pane: the day's chat ↔ a paper's or a task's own (beside a note: the block under the cursor attached), opening it", keys: ["Ctrl+Alt+3"] },
  { id: "sidebar", group: "page", places: ["any"], does: "The sidebar: open or close", keys: ["Ctrl+\\"] },
  { id: "day", group: "page", places: ["any"], does: "The agent's pane: open (on the day's chat) or close", keys: ["Ctrl+|"] },
  { id: "paneLeft", group: "page", places: ["any"], does: "The open pane to the left", keys: ["Alt+Left"] },
  { id: "paneRight", group: "page", places: ["any"], does: "The open pane to the right (in the note, with none: the chat, this block attached)", keys: ["Alt+Right"] },
  // The agent's pane sized by hand (2026-11-22, docs/explorations/
  // chat-width): Z as tmux's zoom, the nudge as Omarchy's Super+−/= for a
  // window, on the arrows Alt+←/→ already move between panes with.
  { id: "paneFlip", group: "page", places: ["any"], does: "The agent's pane: reading (the middle wide) ↔ discussing (the chat wide); each remembers where you left it", keys: ["Alt+Z"] },
  { id: "paneWider", group: "page", places: ["any"], does: "The agent's pane wider, about 100 px (a drag on its edge too)", keys: ["Alt+Shift+Left"] },
  { id: "paneNarrower", group: "page", places: ["any"], does: "The agent's pane narrower, about 100 px", keys: ["Alt+Shift+Right"] },
  // F11 is every app's full-screen key: on the overlay it keeps the sheet
  // as a window, in the window it fills the screen (2026-11-27, the shape
  // pass; it flipped the window back into the overlay before). Ctrl+Alt+P
  // for keyboards whose F-row wants Fn. Ctrl+P was left free on 2026-10-16;
  // since 2026-10-27 it makes a block private (the student's choice),
  // Ctrl+Shift+P the whole note. The id is still "pin", for keys.json.
  { id: "pin", group: "page", places: ["any"], does: "On the overlay: keep it as a window. In the window: full screen and back", keys: ["F11", "Ctrl+Alt+P"] },
  // Where you are, as a path to hand to an agent outside the page
  // (2026-11-03, Where.js): Ctrl+C's Shift, as terminals copy with it.
  { id: "copyPath", group: "page", places: ["any"], does: "Copy the path of what you are on (in a note, with the line), to give to an agent", keys: ["Ctrl+Shift+C"] },
  // The page saves as you write; Ctrl+S, which every hand presses anyway,
  // saves at once and says so (2026-11-25, the keyboard pass), instead of
  // doing nothing.
  { id: "save", group: "page", places: ["any"], does: "Save now, and say so (the page also saves as you write)", keys: ["Ctrl+S"] },
  // The mouse's menu from the keys, where every Windows and GTK program
  // has it (2026-11-25): on the note's cursor, or the dashboard's row.
  { id: "menu", group: "page", places: ["note", "dash", "chat"], does: "The menu a right-click opens, at the cursor, on the row, or on the words selected in an answer", keys: ["Shift+F10", "Menu"] },
  { id: "close", group: "page", places: ["note"], does: "Close the overlay", keys: ["Esc"] },
  { id: "private", group: "page", places: ["note"], does: "Make the whole note private (the agent sees nothing)", keys: ["Ctrl+Shift+P"] },
  { id: "privateBlock", group: "page", places: ["note"], does: "Make the block private, or the blocks selected (again: not private)", keys: ["Ctrl+P"] },
  // A section of the note as a PDF to hand in (2026-11-04, ExportSheet.qml):
  // E for export, with Shift as Ctrl+Shift+P is the note's larger Ctrl+P.
  { id: "exportPdf", group: "page", places: ["note"], does: "Export: the section you are in, or the blocks selected, as PDF, Word or Overleaf", keys: ["Ctrl+Shift+E"] },
  // One project's part of the day (2026-11-11, Focus.js): F for focus;
  // Esc gives the whole day back too.
  { id: "focusSection", group: "page", places: ["note"], does: "Only this project's part of the day: the section you are in (again: the whole day)", keys: ["Ctrl+Shift+F"] },
  // The tasks this day is for, from every note (2026-11-14): T for
  // tasks, as Ctrl+T is all of them.
  { id: "dayTasks", group: "page", places: ["note", "daytasks"], does: "The tasks this day is for, written on any day: open the list, the keys on it (again: fold it)", keys: ["Ctrl+Shift+T"] },
  { id: "dayTaskUp", group: "page", places: ["daytasks"], does: "The day's tasks: the one above", keys: ["Up"] },
  { id: "dayTaskDown", group: "page", places: ["daytasks"], does: "The day's tasks: the one below", keys: ["Down"] },
  { id: "dayTaskGo", group: "page", places: ["daytasks"], does: "The day's tasks: go to its line, on whatever day it was written", keys: ["Enter"] },
  { id: "dayTaskBack", group: "page", places: ["daytasks"], does: "The day's tasks: back to the note, the list left open (any other key is the note's too)", keys: ["Esc"] },

  { id: "bold", group: "write", places: ["note"], does: "Bold", keys: ["Ctrl+B"] },
  { id: "italic", group: "write", places: ["note"], does: "Italic", keys: ["Ctrl+I"] },
  { id: "code", group: "write", places: ["note"], does: "Inline code", keys: ["Ctrl+`", "Ctrl+E"] },
  { id: "strike", group: "write", places: ["note"], does: "Strikethrough", keys: ["Ctrl+Shift+S"] },
  // Notion's, Craft's and Obsidian's key for it (2026-10-27).
  { id: "link", group: "write", places: ["note"], does: "Make a link (with words selected: they are its text)", keys: ["Ctrl+K"] },
  { id: "checkbox", group: "write", places: ["note"], does: "Tick or untick a checkbox; on a line, a bullet or a number, make it one", keys: ["Ctrl+L"] },
  { id: "deadline", group: "write", places: ["note"], does: "Bind a checkbox's date, reschedule or unbind it (again in “due?”: the day to do it, ⏳)", keys: ["Ctrl+D"] },
  // Tab takes the date and keeps you on the line, the way it takes an @
  // or # suggestion (2026-10-27); Enter is a new line, binding it as the
  // line is left.
  { id: "cueAccept", group: "write", places: ["cue"], does: "Make the lit date the deadline and go on writing the line", keys: ["Tab"] },
  { id: "lineUp", group: "write", places: ["note"], does: "Move the line (or the lines selected) up", keys: ["Alt+Up"] },
  { id: "lineDown", group: "write", places: ["note"], does: "Move the line (or the lines selected) down", keys: ["Alt+Down"] },
  { id: "undo", group: "write", places: ["note"], does: "Undo", keys: ["Ctrl+Z"] },
  { id: "redo", group: "write", places: ["note"], does: "Redo", keys: ["Ctrl+Shift+Z", "Ctrl+Y"] },

  // Ctrl+Up/Down walk the blocks as Word and Docs walk paragraphs, so
  // Alt+Up/Down can move a line, as in VS Code (2026-10-16).
  { id: "blockStart", group: "move", places: ["note"], does: "Start of the block (again: the block before)", keys: ["Ctrl+Up"] },
  { id: "blockEnd", group: "move", places: ["note"], does: "End of the block (again: the block after)", keys: ["Ctrl+Down"] },
  { id: "selectBlockStart", group: "move", places: ["note"], does: "Select to the block's start; with a selection, take the block above too", keys: ["Ctrl+Shift+Up"] },
  { id: "selectBlockEnd", group: "move", places: ["note"], does: "Select to the block's end; with a selection, take the block below too", keys: ["Ctrl+Shift+Down"] },
  { id: "noteStart", group: "move", places: ["note"], does: "Top of the note", keys: ["Ctrl+Home"] },
  { id: "noteEnd", group: "move", places: ["note"], does: "End of the note", keys: ["Ctrl+End"] },
  // Days, the way Obsidian's daily notes step them: the next day that has
  // a note, since a day without one has nothing to read. Keys a laptop
  // reaches without Fn first (Home and PgUp are Fn+arrows on many), then
  // the ones a full keyboard knows. Ctrl+[ and ] were Notion's back and on
  // until 2026-10-23, when they became the panes; Alt keeps the brackets.
  // Home, from anywhere (2026-10-24, the student's): today's note in the
  // middle, the keys in it; the side panes stay open.
  { id: "today", group: "move", places: ["any"], does: "Home: today's note, the keys in it (the side panes stay open)", keys: ["Ctrl+H", "Alt+Home"] },
  { id: "dayPrev", group: "move", places: ["note", "dash"], does: "The day before, with a note", keys: ["Alt+[", "Ctrl+PgUp"] },
  { id: "dayNext", group: "move", places: ["note", "dash"], does: "The day after, with a note (and then today)", keys: ["Alt+]", "Ctrl+PgDn"] },
  { id: "find", group: "move", places: ["note", "search"], does: "Find in the note (in find: select the words)", keys: ["Ctrl+F"] },
  // Links (docs/files.md, 2026-10-27), as Obsidian has them: Alt+Enter
  // follows the one the cursor is in (a click does too), and the way back
  // and on again are its navigation keys. Back and on are global: they are
  // about where you are, not about the line you are on.
  // Peek first (2026-12-06, Pedro's pick 1A, docs/explorations/peek-beside):
  // Alt+Enter or a click on a citation or a link opens its card under the
  // line; again, it opens here. Ctrl and a click opens straight away.
  { id: "followLink", group: "move", places: ["note"], does: "Peek at the link or citation the cursor is in; again: open it in a tab (" + ctrlClick() + " too)", keys: ["Alt+Enter"] },
  { id: "followBeside", group: "move", places: ["note"], does: "Open the link or citation the cursor is in, in a tab beside the note", keys: ["Alt+Shift+Enter"] },
  // A citation is one piece to the arrows (2026-12-06); written out to be
  // edited on purpose (2026-12-07, the review: there was no way), as a
  // name is renamed elsewhere in Longhand.
  { id: "citeEdit", group: "move", places: ["note", "peek"], does: "Edit the citation at the cursor: written out, the cursor in it, until it leaves (Alt+click too)", keys: ["F2"] },
  { id: "citeForm", group: "move", places: ["note", "peek"], does: "Switch the citation at the cursor between (Gero 1996) and Gero (1996), in the text", keys: ["Shift+F2"] },
  // One history for whatever the middle shows (2026-10-27): a link
  // followed, the note ↔ the dashboard, a day before or after, a file
  // opened. Ctrl+[ ] are Notion's and Craft's back and forward, free since
  // the panes went to the digits; Ctrl+Alt+←/→ are Obsidian's.
  { id: "linkBack", group: "move", places: ["any"], does: "Back: where the middle was before (a link, a day, the dashboard, a file)", keys: ["Ctrl+[", "Ctrl+Alt+Left"] },
  { id: "linkForward", group: "move", places: ["any"], does: "On again, after going back", keys: ["Ctrl+]", "Ctrl+Alt+Right"] },

  // One word for talking with the agent, "chat", and one key for this
  // block, Ctrl+Enter: the "send" every app knows, and Craft's key for its
  // assistant. The Shift of it is the whole: the one chat (beside a PDF:
  // the paper's). docs/keys-proposal.md, rule 6 (2026-10-27); one chat
  // since 2026-12-01 (docs/agent.md), a block a chip in it.
  { id: "ask", group: "agent", places: ["note"], does: "Chat about this block (with a sign for the agent: it answers first; else the agent's pane, the block attached)", keys: ["Ctrl+Enter"] },
  // The header's "a reply" (2026-12-09, the review: only a click opened it).
  { id: "openReply", group: "agent", places: ["note"], does: "A reply waiting in this note (the header says “a reply”): open it", keys: ["Alt+R"] },
  { id: "dayChat", group: "agent", places: ["any"], does: "The agent's chat (beside a PDF: the paper's)", keys: ["Ctrl+Shift+Enter"] },
  { id: "dayAcceptAll", group: "agent", places: ["margin"], does: "In the agent's pane, on one of an answer's cards (↑ from the box): accept all the cards of that answer", keys: ["Shift+Enter"] },
  { id: "dayDeclineAll", group: "agent", places: ["margin"], does: "In the agent's pane, on one of an answer's cards: decline all the cards of that answer", keys: ["Shift+Del"] },
  { id: "dayHelpful", group: "agent", places: ["chat"], does: "In the agent's pane: its last answer was helpful (again: take it back)", keys: ["Alt+="] },
  { id: "dayNotHelpful", group: "agent", places: ["chat"], does: "In the agent's pane: its last answer was not helpful (again: take it back)", keys: ["Alt+-"] },
  // A long chat (2026-11-22): your own questions one after another, as
  // Zed steps through prompts; ↑ alone is taken by the cards.
  { id: "chatPrevQuestion", group: "agent", places: ["chat"], does: "In the agent's pane: the question you asked before (the first time, your last); before the first, the earlier sessions unfold", keys: ["Alt+Up"] },
  { id: "chatNextQuestion", group: "agent", places: ["chat"], does: "In the agent's pane: the next question you asked; past the last, back to the foot", keys: ["Alt+Down"] },
  // A long answer read from the box (2026-11-28): PgUp went to the box.
  { id: "chatPageUp", group: "agent", places: ["chat"], does: "In the agent's pane: a screen of the conversation up", keys: ["PgUp"] },
  { id: "chatPageDown", group: "agent", places: ["chat"], does: "In the agent's pane: a screen of the conversation down", keys: ["PgDn"] },
  // Scrolled up to read when an answer came (2026-12-09): its "↓ latest".
  { id: "chatLatest", group: "agent", places: ["chat"], does: "In the agent's pane: down to the latest turn", keys: ["Alt+End"] },
  // An answer whole, as written (markdown), without selecting it (2026-12-09).
  { id: "chatCopyLast", group: "agent", places: ["chat"], does: "In the agent's pane: copy its last answer, as written (markdown)", keys: ["Ctrl+Alt+C"] },

  { id: "switchUp", group: "switcher", places: ["switcher"], does: "The match above", keys: ["Up", "Shift+Tab"] },
  { id: "switchDown", group: "switcher", places: ["switcher"], does: "The match below", keys: ["Down", "Tab"] },
  { id: "switchScreenUp", group: "switcher", places: ["switcher"], does: "A screenful of matches up", keys: ["PgUp"] },
  { id: "switchScreenDown", group: "switcher", places: ["switcher"], does: "A screenful of matches down", keys: ["PgDn"] },
  { id: "switchGo", group: "switcher", places: ["switcher"], does: "Open the picked item", keys: ["Enter"] },
  { id: "switchPage", group: "switcher", places: ["switcher"], does: "Open the project's page", keys: ["Shift+Enter"] },
  { id: "switchClose", group: "switcher", places: ["switcher"], does: "Close it, back where you were", keys: ["Esc"] },
  { id: "mentionUp", group: "mention", places: ["mention"], does: "Previous project", keys: ["Up"] },
  { id: "mentionDown", group: "mention", places: ["mention"], does: "Next project", keys: ["Down"] },
  { id: "mentionPick", group: "mention", places: ["mention"], does: "Write its #tag", keys: ["Enter", "Tab"] },
  { id: "mentionClass", group: "mention", places: ["mention"], does: "New section (# Name #tag); on a paper, cite it in the text, Gero (1996)", keys: ["Shift+Enter"] },
  { id: "mentionClose", group: "mention", places: ["mention"], does: "Close the list", keys: ["Esc"] },
  // Citing a paper (docs/zotero.md, "Citing", 2026-12-06): `[@` lists the
  // library; Alt+Enter (followLink) on a citation opens its paper.
  { id: "citeUp", group: "cite", places: ["cite"], does: "Previous paper", keys: ["Up"] },
  { id: "citeDown", group: "cite", places: ["cite"], does: "Next paper", keys: ["Down"] },
  { id: "citePick", group: "cite", places: ["cite"], does: "Cite it, [@key]", keys: ["Enter"] },
  { id: "citePage", group: "cite", places: ["cite"], does: "Cite it and write its page, [@key, p. ]", keys: ["Tab"] },
  // In the text (2026-12-09): `@key`, read "Gero (1996)" (Cites.js).
  { id: "citeInText", group: "cite", places: ["cite"], does: "Cite it in the text, @key: reads Gero (1996)", keys: ["Shift+Enter"] },
  { id: "citeClose", group: "cite", places: ["cite"], does: "Close the list", keys: ["Esc"] },
  // The peek and the sheet beside (2026-12-06, 1A + 2A): Enter opens here,
  // Shift+Enter beside, as Ctrl+O's Enter and Shift+Enter open two ways.
  { id: "peekHere", group: "peek", places: ["peek"], does: "Open it: a paper in a tab beside the note, a note here in the note's place (Back returns)", keys: ["Enter"] },
  { id: "peekBeside", group: "peek", places: ["peek"], does: "Open it in a tab beside the note (Alt+Enter twice from the note)", keys: ["Alt+Enter", "Shift+Enter", "Alt+Shift+Enter"] },
  { id: "peekUp", group: "peek", places: ["peek"], does: "Scroll the card up", keys: ["Up"] },
  { id: "peekDown", group: "peek", places: ["peek"], does: "Scroll the card down", keys: ["Down"] },
  { id: "peekClose", group: "peek", places: ["peek"], does: "Close the card, the cursor where it was (typing closes it too)", keys: ["Esc"] },
  // Esc backs out one level (docs/navigation.md), so in a sheet beside it
  // goes to the note and the sheet stays as its tab (2026-12-07, the
  // review); closing a tab is a key of its own, as a browser's, and Back
  // opens it again.
  // Every tab is written in (2026-12-07): Enter in a note's tab swaps it
  // with the note, which goes to its tab.
  { id: "besideWrite", group: "peek", places: ["beside"], does: "A note's tab: write in it (it swaps places with the note, which takes its tab)", keys: ["Enter"] },
  { id: "besideOut", group: "peek", places: ["beside"], does: "Back to the note; the sheet stays open as its tab", keys: ["Esc"] },
  { id: "besideClose", group: "peek", places: ["beside"], does: "Close this tab (Back opens it again)", keys: ["Ctrl+W"] },
  // As in a browser (2026-12-07, Pedro: "Control Tab and Control Shift Tab
  // to change focus"): the next tab and the one before, round, the keys in
  // it. On a Mac Control+Tab (Cmd+Tab is the system's).
  { id: "tabNext", group: "peek", places: ["any"], does: "The next tab, the keys in it (round to the note's)", keys: ["Ctrl+Tab"] },
  { id: "tabPrev", group: "peek", places: ["any"], does: "The tab before, the keys in it", keys: ["Ctrl+Shift+Tab"] },
  { id: "besideUp", group: "peek", places: ["beside"], does: "Scroll up (a note beside)", keys: ["Up"] },
  { id: "besideDown", group: "peek", places: ["beside"], does: "Scroll down (a note beside)", keys: ["Down"] },
  { id: "besidePageUp", group: "peek", places: ["beside"], does: "A screenful up (a note beside)", keys: ["PgUp"] },
  { id: "besidePageDown", group: "peek", places: ["beside"], does: "A screenful down (a note beside)", keys: ["PgDn"] },


  // F3 as in every Windows program, and the arrows as a PDF's find had
  // them: one find, the note's and a PDF's (2026-11-25).
  { id: "findNext", group: "find", places: ["search"], does: "Next match", keys: ["Enter", "Down", "F3"] },
  { id: "findPrev", group: "find", places: ["search"], does: "Previous match", keys: ["Shift+Enter", "Up", "Shift+F3"] },
  { id: "findGo", group: "find", places: ["search"], does: "Go to the match and close find", keys: ["Ctrl+Enter"] },
  // Esc leaves you on the match, as in every browser and editor; going
  // back to where the search began is its own key.
  { id: "findClose", group: "find", places: ["search"], does: "Close find, on the match", keys: ["Esc"] },
  { id: "findBack", group: "find", places: ["search"], does: "Close find, back where you were", keys: ["Shift+Esc"] },
  // Find and replace (2026-12-09). Ctrl+H, most editors' key for it, is
  // today's note here; Ctrl+Alt+F is VS Code's on a Mac (Cmd+Opt+F). In
  // the replace box Enter and Ctrl+Alt+Enter are VS Code's too, and find's
  // other keys (Esc, the arrows) still work.
  { id: "replace", group: "find", places: ["note", "search", "replace"], does: "Find and replace in the note (in it: back to find)", keys: ["Ctrl+Alt+F"] },
  { id: "replaceOne", group: "find", places: ["replace"], does: "Replace this match, and on to the next", keys: ["Enter"] },
  { id: "replaceAll", group: "find", places: ["replace"], does: "Replace every match (one step to undo)", keys: ["Ctrl+Alt+Enter"] },

  // The list keys of Todoist, Gmail and vim beside the arrows; and the
  // note's own keys for the same acts (Ctrl+L ticks, Ctrl+D asks when).
  { id: "dashUp", group: "dash", places: ["dash"], does: "Move up", keys: ["Up", "K"] },
  { id: "dashDown", group: "dash", places: ["dash"], does: "Move down", keys: ["Down", "J"] },
  { id: "dashFirst", group: "dash", places: ["dash"], does: "First row", keys: ["Home"] },
  { id: "dashLast", group: "dash", places: ["dash"], does: "Last row", keys: ["End"] },
  { id: "dashPageUp", group: "dash", places: ["dash"], does: "A view of rows up", keys: ["PgUp"] },
  { id: "dashPageDown", group: "dash", places: ["dash"], does: "A view of rows down", keys: ["PgDn"] },
  // By date, the bands fold (2026-11-03), as the files' folders do.
  { id: "dashFold", group: "dash", places: ["dash"], does: "The day before (in the week, on the board); elsewhere up to the row's band, and on a band, fold it", keys: ["Left", "H"] },
  { id: "dashUnfold", group: "dash", places: ["dash"], does: "The day after (in the week, on the board); elsewhere open a folded band, and on an open one, into it", keys: ["Right", "L"] },
  // On the board Shift carries the card the arrows move the cursor over
  // (2026-12-10, dragging between days): a day earlier or later, or up and
  // down its day; what is done while Shift is held is one Ctrl+Z.
  { id: "dashFoldAll", group: "dash", places: ["dash"], does: "On the board: carry the task a day earlier (from today: no day). By date: collapse every band", keys: ["Shift+Left", "Shift+H"] },
  { id: "dashUnfoldAll", group: "dash", places: ["dash"], does: "On the board: carry the task a day later. By date: expand every band", keys: ["Shift+Right", "Shift+L"] },
  { id: "dashCarryUp", group: "dash", places: ["dash"], does: "On the board: carry the task up its day (it stays where you put it)", keys: ["Shift+Up", "Shift+K"] },
  { id: "dashCarryDown", group: "dash", places: ["dash"], does: "On the board: carry the task down its day", keys: ["Shift+Down", "Shift+J"] },
  { id: "dashOpen", group: "dash", places: ["dash"], does: "Open the task: its card over the page, with its dates, its priority, what the note says under it and its conversation; on what the agent proposes, asks or did, its chat", keys: ["Enter"] },
  { id: "dashLine", group: "dash", places: ["dash", "card"], does: "Go to its line, in its note", keys: ["Shift+Enter"] },
  { id: "dashDone", group: "dash", places: ["dash", "card"], does: "Done (again: not done); on the agent's proposal, accept (in a card: what the agent asks, when the keys are on it)", keys: ["Space", "E", "Ctrl+L"] },
  { id: "dashWhen", group: "dash", places: ["dash", "card"], does: "Do on: set the day you mean to work on it (⏳)", keys: ["T", "Ctrl+D"] },
  { id: "dashNoDate", group: "dash", places: ["dash", "card"], does: "Take its date off (the day to work on it)", keys: ["Shift+T"] },
  // A week that got away (2026-12-09): every do-on day gone by, to today,
  // one Ctrl+Z taking them all back.
  { id: "dashLateToday", group: "dash", places: ["dash"], does: "Every task shown whose day to work on it has gone by: to today (one Ctrl+Z takes them all back)", keys: ["Alt+T"] },
  // Todoist's quick add (2026-12-09): a box written into today's note.
  { id: "dashAdd", group: "dash", places: ["dash"], does: "Add a task: a box written into today's note (narrowed to one course, under it)", keys: ["Q"] },
  { id: "dashPriority", group: "dash", places: ["dash", "card"], does: "Cycle its priority", keys: ["P"] },
  { id: "dashRename", group: "dash", places: ["dash", "card"], does: "Rename it (its line's words)", keys: ["Ctrl+E", "F2"] },
  { id: "dashDrop", group: "dash", places: ["dash"], does: "Cancel it (the line stays, as cancelled); on the agent's proposal, decline", keys: ["Del", "Backspace"] },
  { id: "dashShelve", group: "dash", places: ["dash"], does: "Set aside: out of the list for now (again: back)", keys: ["S"] },
  { id: "dashKeep", group: "dash", places: ["dash"], does: "Renew: its clock starts again", keys: ["R"] },
  { id: "dashGrade", group: "dash", places: ["dash"], does: "Grade a deadline", keys: ["G"] },
  { id: "dashPlan", group: "dash", places: ["dash"], does: "Ask the agent to plan now", keys: ["Ctrl+R"] },
  { id: "settingsShare", group: "settings", places: ["settings"], does: "What the agent sees of the picked calendar: its classes, or everything", keys: ["Ctrl+Shift+A"] },
  { id: "settingsFetch", group: "settings", places: ["settings"], does: "Fetch the picked calendar now; on Updates, look for a new Longhand now", keys: ["Ctrl+R"] },
  { id: "settingsOpenFolder", group: "settings", places: ["settings"], does: "Open the picked folder in the file manager (the notes', the papers', the exports')", keys: ["Ctrl+Shift+F"] },
  // Settings in sections (2026-11-30, the settings page): a section at a
  // time, and a find box over all of them.
  { id: "settingsSection", group: "settings", places: ["settings"], does: "The next section of Settings", keys: ["Tab"] },
  { id: "settingsSectionBack", group: "settings", places: ["settings"], does: "The section before", keys: ["Shift+Tab"] },
  { id: "themeFlip", group: "settings", places: ["theme", "themeEdit"], does: "The sample note in the theme's other mode, light or dark (in its colours: that mode's colours)", keys: ["Tab"] },
  { id: "themeMake", group: "settings", places: ["theme"], does: "Change your own theme's colours, here; on another theme, make your own from it first", keys: ["Ctrl+E"] },
  // Your own themes named anew or put away (2026-12-09, the review).
  { id: "themeRename", group: "settings", places: ["theme"], does: "On a theme of your own: name it anew", keys: ["F2"] },
  { id: "themeDelete", group: "settings", places: ["theme"], does: "On a theme of your own: delete it, asked first (its folder goes to themes-deleted, beside your themes)", keys: ["Del", "Backspace"] },
  // Your own theme's colours (2026-12-09): ↑↓ pick one, Enter opens its
  // sliders (↑↓ between them, ←→ move one, Shift by ten), Esc back.
  { id: "themeEditHex", group: "settings", places: ["themeEdit"], does: "Type the colour's hex (#a1b2c3), or paste one", keys: ["#"] },
  { id: "themeEditClear", group: "settings", places: ["themeEdit"], does: "Give the colour back to the page: its key taken out of the file, the page's own choice in its place", keys: ["Del", "Backspace"] },
  { id: "themeEditUndo", group: "settings", places: ["themeEdit"], does: "Take back the last colour changed", keys: ["Ctrl+Z"] },
  { id: "themeEditFile", group: "settings", places: ["themeEdit"], does: "Open the theme's file in your editor", keys: ["Ctrl+Shift+E"] },
  { id: "settingsFind", group: "settings", places: ["settings"], does: "Find a setting, in every section", keys: ["Ctrl+F", "/"] },
  // F2 renames and Backspace removes wherever something can be renamed or
  // removed, as on the dashboard (2026-11-25, the keyboard pass).
  { id: "settingsRename", group: "settings", places: ["settings"], does: "Rename the picked calendar", keys: ["Ctrl+E", "F2"] },
  { id: "settingsForget", group: "settings", places: ["settings"], does: "Remove the picked calendar (it asks first); on a font, back to the page's own", keys: ["Del", "Backspace"] },
  // Settings is a list (2026-10-28): ↑↓ walk every setting, these change
  // the picked one; the sound, the pointer and the agent's three sheets had
  // a Ctrl letter each until then.
  { id: "settingsChange", group: "settings", places: ["settings"], does: "Change the picked setting, or open it (a calendar: fetch it now); ←→ step one of a few choices", keys: ["Enter", "Space"] },
  // What's new's card (2026-11-29): each word in its foot is one of these.
  { id: "whatsNewUpdate", group: "settings", places: ["whatsnew"], does: "Update to the newer Longhand (it quits, updates and opens again)", keys: ["Enter"] },
  { id: "whatsNewRelease", group: "settings", places: ["whatsnew"], does: "The release on GitHub, in the browser", keys: ["O"] },
  { id: "whatsNewHide", group: "settings", places: ["whatsnew"], does: "Not this version: the line under the date goes until the next", keys: ["Del", "Backspace"] },
  { id: "whatsNewLook", group: "settings", places: ["whatsnew"], does: "Look for a newer Longhand now (one request to GitHub)", keys: ["Ctrl+R"] },
  // The update card (2026-12-05): the rest of the changes under the
  // highlights, the versions before and after, and a failed update's log.
  { id: "whatsNewAll", group: "settings", places: ["whatsnew"], does: "Every change, or only the highlights", keys: ["Tab"] },
  { id: "whatsNewOlder", group: "settings", places: ["whatsnew"], does: "What was new in the version before", keys: ["Left"] },
  { id: "whatsNewNewer", group: "settings", places: ["whatsnew"], does: "What is new in the version after", keys: ["Right"] },
  { id: "whatsNewLog", group: "settings", places: ["whatsnew"], does: "An update that did not finish: what it said, in its log", keys: ["L"] },
  { id: "notebookCorrect", group: "settings", places: ["notebook"], does: "Correct the picked note in your words (Enter too)", keys: ["Ctrl+E", "F2"] },
  { id: "notebookForget", group: "settings", places: ["notebook"], does: "Forget the picked note, or take a correction back (it asks first)", keys: ["Del", "Backspace"] },
  // The agent's three sheets (2026-12-09, the review: their keys were
  // written into the page, so ? listed none and none could be moved).
  // Where Del removes, Backspace does too: a MacBook has no Del of its own.
  { id: "checkinLess", group: "settings", places: ["checkin"], does: "In the check-in: the picked line a step to the left (an empty one: the middle)", keys: ["Left"] },
  { id: "checkinMore", group: "settings", places: ["checkin"], does: "In the check-in: the picked line a step to the right (an empty one: the middle)", keys: ["Right"] },
  { id: "checkinClear", group: "settings", places: ["checkin"], does: "In the check-in: clear the picked line", keys: ["Backspace"] },
  { id: "checkinKeep", group: "settings", places: ["checkin"], does: "Keep this week's check-in", keys: ["Enter"] },
  { id: "checkinSkip", group: "settings", places: ["checkin"], does: "Skip this week's check-in (it asks first once anything is answered)", keys: ["Del", "Shift+Backspace"] },
  { id: "autonomyLess", group: "settings", places: ["autonomy"], does: "What the agent may do: the picked kind's level to the left (ask me · do it and tell me · never)", keys: ["Left"] },
  { id: "autonomyMore", group: "settings", places: ["autonomy"], does: "What the agent may do: the picked kind's level to the right", keys: ["Right"] },
  { id: "autonomyNext", group: "settings", places: ["autonomy"], does: "What the agent may do: the picked kind's next level, round", keys: ["Space", "Enter"] },
  // Back to where everything starts (2026-12-09), pressed twice.
  { id: "autonomyReset", group: "settings", places: ["autonomy"], does: "What the agent may do: every kind back to ask me (press it twice)", keys: ["R"] },
  { id: "foldersSwitch", group: "settings", places: ["folders"], does: "The folders the agent may search: switch the picked one; on how far back it reads, whether a day before it may still be attached to a message", keys: ["Space", "Enter"] },
  { id: "horizonEarlier", group: "settings", places: ["folders"], does: "How far back the agent reads: a month earlier", keys: ["Left"] },
  { id: "horizonLater", group: "settings", places: ["folders"], does: "How far back the agent reads: a month later", keys: ["Right"] },
  { id: "horizonYearEarlier", group: "settings", places: ["folders"], does: "How far back the agent reads: a year earlier", keys: ["Shift+Left"] },
  { id: "horizonYearLater", group: "settings", places: ["folders"], does: "How far back the agent reads: a year later", keys: ["Shift+Right"] },
  { id: "horizonDefault", group: "settings", places: ["folders"], does: "How far back the agent reads: back to the default, the first day it kept", keys: ["Del", "Backspace"] },
  // The first run's "Another folder" (2026-11-29): the path typed, as a
  // shell completes one, or picked where the system has a picker of its own.
  { id: "setupComplete", group: "setup", places: ["setup"], does: "In the folder's path: complete the folder's name (several: they are listed)", keys: ["Tab"] },
  { id: "setupPick", group: "setup", places: ["setup"], does: "In the folder's path: choose it in " + (onMac ? "Finder" : onWindows ? "Explorer" : "the file chooser") + (onMac || onWindows ? "" : " (not on Omarchy)"), keys: ["Ctrl+B"] },
  { id: "problemNotes", group: "setup", places: ["problem"], does: "Your notes folder not there (moved, renamed): choose where it is now", keys: ["Enter"] },
  // The note's key for talking about a block, on a row (2026-10-20; Alt+→
  // until 2026-10-23, now the panes'): the agent summoned to think the
  // task through.
  { id: "dashNextAsk", group: "dash", places: ["dash"], does: "Next thing from the agent to settle (round again at the end)", keys: ["N"] },
  { id: "dashPrevAsk", group: "dash", places: ["dash"], does: "The one before it", keys: ["Shift+N"] },
  // C is Todoist's comment key, and the word on the row; Ctrl+Enter is
  // the note's key for the same chat (2026-10-27, no longer done here).
  { id: "dashFollow", group: "dash", places: ["dash"], does: "Follow the link in its line (a paper: open it where it was left); on the board, what the agent asks or proposes: see it whole beside it (Esc puts it away)", keys: ["Alt+Enter"] },
  { id: "dashTalk", group: "dash", places: ["dash", "card"], does: "Chat about it (its card opens, the keys in its chat)", keys: ["C", "Ctrl+Enter"] },
  { id: "cardChat", group: "dash", places: ["card"], does: "Into the card's chat", keys: ["Tab"] },
  { id: "cardFields", group: "dash", places: ["chat"], does: "In a task's card: from its chat back to its keys (onto what the agent asks first)", keys: ["Shift+Tab"] },
  { id: "cardNext", group: "dash", places: ["card"], does: "Down the card: what the agent asks, its cards in the chat, the chat box; on the right, the next field", keys: ["Down", "J"] },
  { id: "cardPrev", group: "dash", places: ["card"], does: "Up the card (from the start of its chat box too); on the right, the field before", keys: ["Up", "K"] },
  { id: "cardLeft", group: "dash", places: ["card"], does: "From the fields over to what the agent asks, or the chat", keys: ["Left"] },
  { id: "cardRight", group: "dash", places: ["card"], does: "Over to the fields", keys: ["Right"] },
  { id: "cardAct", group: "dash", places: ["card"], does: "Change the field the keys are on", keys: ["Enter"] },
  { id: "cardDue", group: "dash", places: ["card"], does: "Due: the day it is owed (📅)", keys: ["D"] },
  { id: "cardNoDue", group: "dash", places: ["card"], does: "Take its due date off", keys: ["Shift+D"] },
  { id: "cardLine", group: "dash", places: ["card"], does: "Write a line under the task, in its note", keys: ["N"] },
  { id: "cardLink", group: "dash", places: ["card"], does: "Link a note or a paper under the task, picked by its name", keys: ["L"] },
  { id: "cardUnlink", group: "dash", places: ["card"], does: "Take a link the agent added (◇) off the card; on what the agent asks, decline it", keys: ["Del", "Backspace"] },
  { id: "cardDocOlder", group: "dash", places: ["doc"], does: "The version before", keys: ["Left", "H"] },
  { id: "cardDocNewer", group: "dash", places: ["doc"], does: "The version after", keys: ["Right", "L"] },
  { id: "cardDocRestore", group: "dash", places: ["doc"], does: "Back to the version shown, as a new version (nothing after it is lost)", keys: ["R"] },
  { id: "cardDocRemove", group: "dash", places: ["doc"], does: "Off the shelf (its versions are kept)", keys: ["Del", "Backspace"] },
  { id: "cardDocCopy", group: "dash", places: ["doc"], does: "Copy the words selected in it, or the whole document (as markdown)", keys: ["Ctrl+C"] },
  { id: "cardDocDown", group: "dash", places: ["doc"], does: "Scroll down", keys: ["Down", "J"] },
  { id: "cardDocUp", group: "dash", places: ["doc"], does: "Scroll up", keys: ["Up", "K"] },
  { id: "dayToCard", group: "dash", places: ["chat"], does: "In today's chat, one task attached: its card, what you wrote sent there", keys: ["Ctrl+Enter"] },
  // Its section found among its course's, the PDF named after it; the
  // deadline stays open — handing it in is the person's (plan.md item 13).
  { id: "dashExport", group: "dash", places: ["dash"], does: "Export its section, named after it (it stays open)", keys: ["Ctrl+Shift+E"] },
  { id: "dashUndo", group: "dash", places: ["dash", "card", "lists"], does: "Take back the last change made here (it says which); in the sidebar, a deadline ticked or a project archived", keys: ["Ctrl+Z"] },
  { id: "dashBack", group: "dash", places: ["dash"], does: "Clear the search; then back to the note", keys: ["Esc"] },
  // The course strip above the list (2026-11-03): ↑ from the first row
  // climbs onto it. Its ⌕ takes what is typed while the strip's cursor is
  // on it, as a box would; the rest of the strip is keys.
  { id: "dashCheckin", group: "dash", places: ["dash"], does: "How Longhand feels this week: the one-minute check-in", keys: ["F"] },
  { id: "dashSearch", group: "dash", places: ["dash", "strip"], does: "Search the list: the strip's ⌕, typing (words, or a #tag)", keys: ["/", "Ctrl+F"] },
  { id: "dashStrip", group: "dash", places: ["dash"], does: "The course strip, on the course picked", keys: ["#"] },
  { id: "dashCourse", group: "dash", places: ["dash", "strip"], does: "Only that course: the strip's first, second… (0: all)",
    keys: ["1", "2", "3", "4", "5", "6", "7", "8", "9"] },
  { id: "dashAll", group: "dash", places: ["dash", "strip"], does: "Every course again", keys: ["0"] },
  { id: "dashWeek", group: "dash", places: ["dash", "strip"], does: "The week: a band a day", keys: ["W"] },
  { id: "dashBoard", group: "dash", places: ["dash", "strip"], does: "The board: a column a day", keys: ["B"] },
  { id: "dashOrder", group: "dash", places: ["dash", "strip"], does: "The next view: the week, the board, by course", keys: ["O"] },
  // U for Unplanned, A for After (2026-12-02; N and L were asked for, and
  // are the agent's next and the day after).
  { id: "dashRail", group: "dash", places: ["dash", "margin"], does: "Unplanned: to the tasks with no day, again back (beside a pane, on the board, it shows them there; from a card of today's chat, shows or hides them)", keys: ["U"] },
  { id: "dashAfter", group: "dash", places: ["dash"], does: "After the week: to the tasks past the seven days, again back", keys: ["A"] },
  { id: "stripPrev", group: "dash", places: ["strip"], does: "The chip before (its course shown at once, until Space keeps one)", keys: ["Left"] },
  { id: "stripNext", group: "dash", places: ["strip"], does: "The chip after", keys: ["Right"] },
  { id: "stripAdd", group: "dash", places: ["strip"], does: "Keep this course, so the next Space adds another (again: take it out)", keys: ["Space"] },
  { id: "stripUnfold", group: "dash", places: ["strip"], does: "Unfold the strip: every course with what it holds; in it, only this one", keys: ["Enter"] },
  { id: "stripUp", group: "dash", places: ["strip"], does: "Unfolded: the row above", keys: ["Up"] },
  { id: "stripDown", group: "dash", places: ["strip"], does: "Down to the list; unfolded: the row below", keys: ["Down"] },
  { id: "stripClear", group: "dash", places: ["strip"], does: "Clear what is typed, then the courses; then back to the list (unfolded: fold)", keys: ["Esc"] },

  { id: "calPrevDay", group: "calendar", places: ["calendar"], does: "Previous day", keys: ["Left"] },
  { id: "calNextDay", group: "calendar", places: ["calendar"], does: "Next day", keys: ["Right"] },
  { id: "calPrevWeek", group: "calendar", places: ["calendar"], does: "A week back", keys: ["Up"] },
  { id: "calNextWeek", group: "calendar", places: ["calendar"], does: "A week on", keys: ["Down"] },
  { id: "calPrevMonth", group: "calendar", places: ["calendar"], does: "A month back", keys: ["Ctrl+Left", "PgUp"] },
  { id: "calNextMonth", group: "calendar", places: ["calendar"], does: "A month on", keys: ["Ctrl+Right", "PgDn"] },
  { id: "calToday", group: "calendar", places: ["calendar"], does: "Today", keys: ["Home"] },
  { id: "calOpen", group: "calendar", places: ["calendar"], does: "Open the day here", keys: ["Enter"] },
  { id: "calLists", group: "calendar", places: ["calendar"], does: "Down into the lists under it: the day's deadlines, the papers read that day, the projects", keys: ["Tab"] },
  // The walk the other way round lands on the projects, the list used most
  // (plan.md item 19, 2026-11-17).
  { id: "calProjects", group: "calendar", places: ["calendar"], does: "Straight to the projects", keys: ["Shift+Tab"] },
  // Esc closes the sidebar from anywhere in Time (2026-12-05): going back
  // inside it is ← and Backspace, so the sidebar's depth never adds an Esc.
  // In the lists it went back one list at a time until then, and the
  // sidebar opened again where it was left, so it took up to four.
  { id: "calBack", group: "calendar", places: ["calendar", "lists"], does: "Close the sidebar (back where you were; letters being typed stop first, and a Zotero paper's PDF being got on its card is stopped first)", keys: ["Esc"] },

  // One walk under the calendar (plan.md item 19, 2026-11-17): the arrows
  // go on from one list into the next; Tab only skips a list.
  { id: "listUp", group: "lists", places: ["lists"], does: "Move up (at a list's top, on into the list above)", keys: ["Up"] },
  { id: "listDown", group: "lists", places: ["lists"], does: "Move down (at a list's end, on into the list below)", keys: ["Down"] },
  { id: "listFirst", group: "lists", places: ["lists"], does: "The first row under the calendar (inside a project: its first)", keys: ["Home"] },
  { id: "listLast", group: "lists", places: ["lists"], does: "The last project (inside one: its last row)", keys: ["End"] },
  { id: "listScreenUp", group: "lists", places: ["lists"], does: "Inside a project: a screenful up", keys: ["PgUp"] },
  { id: "listScreenDown", group: "lists", places: ["lists"], does: "Inside a project: a screenful down", keys: ["PgDn"] },
  // In a tab, from any list (2026-12-07, Pedro: "there is no way to open
  // in a different tab"): Enter opens here, Alt+Enter in a tab, as
  // Ctrl+click and a middle click do; in the note Alt+Enter peeks first.
  { id: "openTab", group: "lists", places: ["lists", "calendar", "files", "switcher"], does: "Open it in a tab, the note kept (" + ctrlClick() + ", middle click)", keys: ["Alt+Enter"] },
  { id: "listOpen", group: "lists", places: ["lists"], does: "Open it (a deadline: go to its line; a fold: open or close it)", keys: ["Enter"] },
  // The note's tick, on a deadline of the day (2026-10-17).
  // Space too since 2026-11-25, the dashboard's own key for it.
  { id: "listDone", group: "lists", places: ["lists"], does: "A deadline: done (again: not done)", keys: ["Space", "Ctrl+L"] },
  { id: "listInto", group: "lists", places: ["lists"], does: "Into a project's notes (inside one: open a fold)", keys: ["Right"] },
  { id: "listClass", group: "lists", places: ["lists"], does: "A project: a new section for it in today's note (# Name #tag)", keys: ["Shift+Enter"] },
  // Alt only (2026-11-25): a bare letter in the sidebar finds a project,
  // so P and W worked inside a project and not on one.
  { id: "listPage", group: "lists", places: ["lists"], does: "The project's page: its papers, files, notes and deadlines in one scroll (on a project, or inside one)", keys: ["Alt+P"] },
  // The week (2026-11-17): the supervisor's update and the research diary.
  { id: "listWeek", group: "lists", places: ["lists"], does: "The project's week: what was done, written and read, what is coming, what to ask (on a project, or inside one)", keys: ["Alt+W"] },
  // `#` went to reaching a project by its letters (2026-11-17), as the
  // switcher's "#th"; the tag is the T of "puts the tag".
  // A paper of the project's Zotero collection (2026-12-06; its card says
  // both): the item picked in Zotero, and its key for citing it.
  { id: "listZotero", group: "lists", places: ["lists"], does: "Inside a project, a Zotero paper: show it in Zotero", keys: ["Alt+O"] },
  { id: "listBrowser", group: "lists", places: ["lists"], does: "Inside a project, a Zotero paper with no PDF here: open the article's page in the browser (its DOI), and take its PDF from Downloads", keys: ["Alt+B"] },
  // One key for the whole of To get (2026-12-08, Pedro: "go ahead";
  // docs/zotero.md, Next 1): each paper got as Enter gets one, several at
  // once, nothing opened; what only the person can get waits for them.
  { id: "listGetAll", group: "lists", places: ["lists"], does: "Inside a project: get every PDF of To get into Zotero at once (those that need your browser wait for Enter)", keys: ["Alt+A"] },
  { id: "listAddPaper", group: "lists", places: ["lists"], does: "Inside a project: add the paper whose DOI or link you copied to its Zotero collection, and get its PDF (on its card, once one is in: another)", keys: ["Alt+N"] },
  { id: "listScholar", group: "lists", places: ["lists"], does: "Inside a project, a Zotero paper: search Google Scholar for its title, and take its PDF from Downloads", keys: ["Alt+G"] },
  { id: "listCopyTitle", group: "lists", places: ["lists"], does: "Inside a project, a Zotero paper: copy its title", keys: ["Alt+T"] },
  { id: "listCopyDoi", group: "lists", places: ["lists"], does: "Inside a project, a Zotero paper: copy its DOI", keys: ["Alt+D"] },
  { id: "listCite", group: "lists", places: ["lists"], does: "Inside a project, a Zotero paper: copy its citation, [@key]", keys: ["Alt+C"] },
  { id: "listTag", group: "lists", places: ["lists"], does: "A project: put its #tag at the cursor", keys: ["Ctrl+Enter"] },
  // Archived projects (2026-12-06, docs/explorations/archive): Del means
  // "set aside, kept" here as on the dashboard and the shelf. It asks
  // first; Ctrl+Z (dashUndo) takes it back.
  { id: "listArchive", group: "lists", places: ["lists"], does: "A project: archive it, asking first (on an archived one: back to current)", keys: ["Del"] },
  { id: "listNext", group: "lists", places: ["lists"], does: "Skip to the next list (after the projects: the calendar)", keys: ["Tab"] },
  { id: "listPrev", group: "lists", places: ["lists"], does: "Skip to the list before (before the first: the calendar)", keys: ["Shift+Tab"] },
  { id: "listBack", group: "lists", places: ["lists"], does: "Back out of the lists, to the calendar (inside a project: out of it; ← on an open fold closes it)", keys: ["Left", "Backspace"] },
  // Type to go (plan.md item 19): no field to open, the letters pick.
  // Since 2026-11-22 any letter starts it; `#` still does, as in the
  // switcher. Letters are no longer the lists' keys for it (above).
  { id: "sideReach", group: "lists", places: ["calendar", "lists"], does: "Find a project: type its letters (th picks #thesis), Enter its notes, Shift+Enter a section, Ctrl+Enter its tag (↑↓ the other matches, Esc stops)", keys: ["#"] },

  { id: "filesUp", group: "files", places: ["files"], does: "Move up", keys: ["Up", "K"] },
  { id: "filesDown", group: "files", places: ["files"], does: "Move down", keys: ["Down", "J"] },
  { id: "filesOpen", group: "files", places: ["files"], does: "Open the file here (a folder: open or fold it)", keys: ["Enter"] },
  { id: "filesInto", group: "files", places: ["files"], does: "Open the folder (open: into it)", keys: ["Right", "L"] },
  { id: "filesOut", group: "files", places: ["files"], does: "Fold the folder (folded: up to the one it is in)", keys: ["Left", "H"] },
  { id: "filesFilter", group: "files", places: ["files"], does: "Filter by name", keys: ["/", "Ctrl+F"] },
  { id: "filesBack", group: "files", places: ["files"], does: "Clear the filter; else close the sidebar", keys: ["Esc"] },

  // A PDF in the middle (docs/files.md, step 5): read, never written, so
  // bare letters are free to be its keys, as in any reader.
  { id: "pdfDown", group: "pdf", places: ["pdf"], does: "Scroll down", keys: ["Down", "J"] },
  { id: "pdfUp", group: "pdf", places: ["pdf"], does: "Scroll up", keys: ["Up", "K"] },
  { id: "pdfLeft", group: "pdf", places: ["pdf"], does: "Sideways, when sized up past the fit (or on a page wider than the others)", keys: ["Left", "H"] },
  { id: "pdfRight", group: "pdf", places: ["pdf"], does: "Sideways the other way", keys: ["Right", "L"] },
  { id: "pdfNextPage", group: "pdf", places: ["pdf"], does: "The next page; a page taller than the view, a view at a time", keys: ["PgDn", "Space"] },
  { id: "pdfPrevPage", group: "pdf", places: ["pdf"], does: "The page before (a view, on a tall page)", keys: ["PgUp", "Shift+Space"] },
  { id: "pdfFirst", group: "pdf", places: ["pdf"], does: "The first page", keys: ["Home"] },
  { id: "pdfLast", group: "pdf", places: ["pdf"], does: "The last page", keys: ["End"] },
  { id: "pdfGoto", group: "pdf", places: ["pdf"], does: "Jump to a page number", keys: ["G"] },
  { id: "pdfBigger", group: "pdf", places: ["pdf"], does: "Larger (or Ctrl+wheel up, or a pinch)", keys: ["Plus", "="] },
  { id: "pdfSmaller", group: "pdf", places: ["pdf"], does: "Smaller (or Ctrl+wheel down, or a pinch)", keys: ["-"] },
  { id: "pdfFit", group: "pdf", places: ["pdf"], does: "Fit again; fitted, switch between its text and the whole page", keys: ["0"] },
  { id: "pdfFind", group: "pdf", places: ["pdf"], does: "Find in it, every place listed (Enter: next, Shift+Enter: before)", keys: ["Ctrl+F", "/"] },
  { id: "pdfOpen", group: "pdf", places: ["pdf"], does: "Open it in its own application", keys: ["O"] },
  // The foot's "reading note" (2026-12-09, the review: no key opened it).
  { id: "pdfReadingNote", group: "pdf", places: ["pdf"], does: "Open the paper's reading note, its marks and comments written out (the back key returns)", keys: ["N"] },
  { id: "pdfDark", group: "pdf", places: ["pdf"], does: "Dark pages: the paper in the theme's colours (again: as printed); kept for this paper", keys: ["I"] },
  { id: "pdfOcr", group: "pdf", places: ["pdf"], does: "A scan: read its words (OCR), into a copy that takes its place; the scan is not written", keys: ["R"] },
  { id: "pdfMark", group: "pdf", places: ["pdf"], does: "Highlight the words selected; on a mark clicked, make it a highlight", keys: ["F", "M"] },
  { id: "pdfQuestion", group: "pdf", places: ["pdf"], does: "Mark the words selected as a question; on a mark clicked, make it one", keys: ["Q"] },
  // `c` comments (2026-12-05, Pedro: "change 'n' of note for 'c' of
  // comment, that gets no agent response, but is recorded nevertheless").
  // The id stays pdfNote, so a key moved in keys.json still applies.
  { id: "pdfNote", group: "pdf", places: ["pdf"], does: "Comment: on the words selected (kept as a highlight), else on the mark clicked or the last one made; kept in the reading note, never sent to the agent to answer", keys: ["C"] },
  { id: "pdfRemove", group: "pdf", places: ["pdf"], does: "Remove the mark clicked, and its comment", keys: ["X", "Del", "Backspace"] },
  { id: "pdfUndo", group: "pdf", places: ["pdf"], does: "Bring back the mark just removed, with its comment and name", keys: ["U", "Ctrl+Z"] },
  { id: "pdfAcronyms", group: "pdf", places: ["pdf"], does: "The paper's acronyms: each underlined on the pages, and a list to find one by its letters or words", keys: ["A"] },
  // The paper's own table of contents (2026-12-09, the audit), read only
  // when it is asked for.
  { id: "pdfContents", group: "pdf", places: ["pdf"], does: "Its contents, as the PDF lists them: a list to go to a heading from (as it is typed, it narrows)", keys: ["T"] },
  { id: "pdfGo", group: "pdf", places: ["pdf"], does: "On what is under the pointer (or the mark clicked): an acronym, to where the paper spells it out (back: the back key); a question, its answer in the paper's chat; else (a highlight, a question not asked) the paper's chat with it attached", keys: ["Enter"] },
  { id: "pdfFileIt", group: "pdf", places: ["pdf"], does: "In a document the agent proposes to file, opened from its row on the dashboard: file it as the row says, and back to the dashboard", keys: ["E"] },
  { id: "pdfDecline", group: "pdf", places: ["pdf"], does: "In a document the agent proposes to file, opened from its row on the dashboard: decline it, and back to the dashboard", keys: ["D"] },
  { id: "pdfClose", group: "pdf", places: ["pdf"], does: "Let go of the mark clicked (a click on the page away from it does too) or the words selected; then close it, back to the note (beside the note: back to the note, the paper kept as its tab)", keys: ["Esc"] },
  { id: "paperUp", group: "paper", places: ["paper"], does: "The mark above (the PDF goes to it)", keys: ["Up", "K"] },
  { id: "paperDown", group: "paper", places: ["paper"], does: "The mark below (the PDF goes to it)", keys: ["Down", "J"] },
  { id: "paperOpen", group: "paper", places: ["paper"], does: "To the paper's chat: on the first row, about the paper as a whole; on a mark, with it attached (or the ones kept)", keys: ["Enter"] },
  { id: "paperKeep", group: "paper", places: ["paper"], does: "Keep this mark, to attach several together (again: let go)", keys: ["Space"] },
  { id: "paperChat", group: "paper", places: ["paper"], does: "To the paper's chat, nothing attached", keys: ["Tab"] },
  { id: "paperEdit", group: "paper", places: ["paper"], does: "To this mark in the PDF, to change its kind, comment on it or remove it (a click on the row does the same)", keys: ["Right"] },
  { id: "paperAll", group: "paper", places: ["paper"], does: "Every mark", keys: ["1"] },
  { id: "paperHighlights", group: "paper", places: ["paper"], does: "Only the highlights", keys: ["2"] },
  { id: "paperQuestions", group: "paper", places: ["paper"], does: "Only the questions, the waiting ones first", keys: ["3"] },
  { id: "paperAskWaiting", group: "paper", places: ["paper"], does: "Ask every waiting question at once, answered one by one", keys: ["Ctrl+Enter"] },
  { id: "paperBack", group: "paper", places: ["paper"], does: "Let go of the marks kept; then close the pane (from the chat, Esc comes back here)", keys: ["Esc"] },

  { id: "exportDown", group: "export", places: ["export"], does: "The next block", keys: ["Down", "J"] },
  { id: "exportUp", group: "export", places: ["export"], does: "The block before", keys: ["Up", "K"] },
  { id: "exportPageDown", group: "export", places: ["export"], does: "A screenful of blocks down", keys: ["PgDn"] },
  { id: "exportPageUp", group: "export", places: ["export"], does: "A screenful of blocks up", keys: ["PgUp"] },
  { id: "exportPick", group: "export", places: ["export"], does: "Put the block in, or leave it out", keys: ["Space"] },
  // Every block at once, and back to what was found (2026-12-09, the review).
  { id: "exportAll", group: "export", places: ["export"], does: "Every block in; with every one in, all out", keys: ["A"] },
  { id: "exportReset", group: "export", places: ["export"], does: "The blocks as they were found for this section", keys: ["R"] },
  { id: "exportPrevSection", group: "export", places: ["export"], does: "From a deadline: the section found before (its likelier one)", keys: ["Left"] },
  { id: "exportNextSection", group: "export", places: ["export"], does: "From a deadline: the next section found", keys: ["Right"] },
  { id: "exportLook", group: "export", places: ["export"], does: "The look: plain or your " + (onWindows ? "Windows colours" : onMac ? "macOS colours" : "Omarchy theme"), keys: ["L"] },
  { id: "exportFormat", group: "export", places: ["export"], does: "The file: a PDF to hand in, Word (its citations set, for whoever edits in Word), or a .zip for Overleaf (main.tex citing with \\cite, references.bib)", keys: ["W"] },
  { id: "exportTitle", group: "export", places: ["export"], does: "Edit the title (Tab: on to your name; Enter: back to the blocks; Esc: as it was)", keys: ["Tab"] },
  { id: "exportWrite", group: "export", places: ["export"], does: "Write the PDF and open it", keys: ["Enter"] },
  { id: "exportFolder", group: "export", places: ["export"], does: "Open the folder it is written to", keys: ["O"] },
  { id: "exportClose", group: "export", places: ["export"], does: "Close it, back to the note (or the dashboard it came from)", keys: ["Esc"] },

  { id: "marginUp", group: "margin", places: ["margin", "chat"], does: "Previous proposal (from the start of the box: into the proposals, or the other chats' lines; in a task's card, up the card)", keys: ["Up"] },
  { id: "marginDown", group: "margin", places: ["margin"], does: "Next proposal, then the box", keys: ["Down"] },
  { id: "marginAccept", group: "margin", places: ["margin"], does: "Do what the proposal says", keys: ["Enter", "Space"] },
  { id: "marginDecline", group: "margin", places: ["margin"], does: "Decline what you are talking about (a question: set it aside; a thing done: undo it)", keys: ["Del", "Backspace"] },
  { id: "marginHelpful", group: "margin", places: ["margin"], does: "The reply was helpful (again: take it back)", keys: ["Plus", "="] },
  { id: "marginNotHelpful", group: "margin", places: ["margin"], does: "The reply was not helpful (again: take it back)", keys: ["-"] },
  { id: "chatSend", group: "margin", places: ["chat"], does: "Send what you wrote", keys: ["Enter"] },
  // Words selected in an answer keep the keys where they were: the note,
  // the sidebar's lists, the PDF (Page.qml, chatSelectionKey).
  { id: "chatAnswer", group: "margin", places: ["chat", "pdf", "paper", "note", "lists"], does: "Reply to the words selected in the agent's answer (several, each attached)", keys: ["Ctrl+R"] },
  // Esc lets go of what is passing (an answer coming, a card picked), then
  // closes the pane and the keys go back where they were (2026-12-05: a
  // block's chat went back to the day's first). A paper's chat goes to its
  // marks, and Esc there closes: two at most.
  { id: "marginBack", group: "margin", places: ["margin", "chat"], does: "While the agent answers: stop it, your words back in the box (on a card: back to the box); in a paper's chat, to its marks; else close the pane", keys: ["Esc"] }
]

// The text field's own keys: shown, never moved, and never taken. `keys`
// are what a binding may not land on in those places.
var fixed = [
  { group: "typing", places: ["note"], does: "New line; on an empty list item, step out a level, then leave the list", show: ["Enter"], keys: ["Enter"] },
  { group: "typing", places: ["note"], does: "New line in the same block", show: ["Shift+Enter"], keys: ["Shift+Enter"] },
  // The conversation box wraps and grows (ChatField, 2026-10-25): Enter
  // sends, so a new line in a message is Shift+Enter.
  { group: "typing", places: ["chat"], does: "New line in what you write", show: ["Shift+Enter"], keys: ["Shift+Enter"] },
  // A chip says what the next message is about (Page.chipKey, 2026-11-30).
  { group: "typing", places: ["chat"], does: "At the box's start: let go of the last chip (with words after the cursor, the first press marks it)", show: ["Backspace"], keys: ["Backspace"] },
  { group: "typing", places: ["note"], does: "Nest or un-nest the line (or every line selected)", show: ["Tab", "Shift+Tab"], keys: ["Tab", "Shift+Tab"] },
  { group: "typing", places: ["note", "search", "chat", "switcher", "mention", "cite", "cue"],
    does: onMac ? "Move; by word with Opt, to the line's ends with Cmd" : "Move; by word with Ctrl",
    show: onMac ? ["Left", "Right", "Up", "Down", "Alt+Left", "Alt+Right", "Ctrl+Left", "Ctrl+Right"] : ["Left", "Right", "Up", "Down", "Ctrl+Left", "Ctrl+Right"],
    keys: onMac ? ["Left", "Right", "Alt+Left", "Alt+Right", "Ctrl+Left", "Ctrl+Right", "Home", "End"] : ["Left", "Right", "Ctrl+Left", "Ctrl+Right", "Home", "End"] },
  // Up and down are the note's lines; a one-line box lends them out (the
  // conversation box's ↑ goes to the proposals). Reserved, not shown twice.
  { group: "typing", places: ["note"], does: "Move a line", show: [], keys: ["Up", "Down"] },
  // The note is a column of lines, not one field, so a screen at a time is
  // the editor's own (NoteEditor.pageStep, 2026-11-25).
  { group: "typing", places: ["note"], does: "A screen up or down; with Shift, selecting", show: ["PgUp", "PgDn"], keys: ["PgUp", "PgDn", "Shift+PgUp", "Shift+PgDn"] },
  { group: "typing", places: ["note", "search", "chat", "switcher"], does: "Select, across lines too; by word with " + (onMac ? "Opt" : "Ctrl"), show: ["Shift+Left", "Shift+Right", "Shift+Up", "Shift+Down"],
    keys: ["Shift+Left", "Shift+Right", "Shift+Up", "Shift+Down", "Ctrl+Shift+Left", "Ctrl+Shift+Right", "Shift+Home", "Shift+End", "Ctrl+Shift+Home", "Ctrl+Shift+End"]
      .concat(onMac ? ["Alt+Shift+Left", "Alt+Shift+Right", "Ctrl+Shift+Up", "Ctrl+Shift+Down"] : []) },
  // In the note Ctrl+A climbs (NoteEditor.selectAllStep); the one-line boxes
  // take it as select all. Esc in the note lets go of a selection before it
  // closes anything, so it is shown here and reserved by "close" above.
  { group: "typing", places: ["note"], does: "Select the line; again: its item, list, block, section, a step wider each time, up to the note", show: ["Ctrl+A"], keys: ["Ctrl+A"] },
  { group: "typing", places: ["search", "chat", "switcher"], does: "Select all", show: ["Ctrl+A"], keys: ["Ctrl+A"] },
  { group: "typing", places: ["note"], does: "Let go of a selection (Esc again: close the overlay)", show: ["Esc"], keys: [] },
  { group: "typing", places: ["note", "search", "chat", "switcher"], does: "Copy, cut, paste", show: ["Ctrl+C", "Ctrl+X", "Ctrl+V"], keys: ["Ctrl+C", "Ctrl+X", "Ctrl+V"] },
  { group: "typing", places: ["note", "search", "chat", "switcher", "strip", "mention", "cite", "cue"],
    does: onMac ? "Delete a letter; a word with Opt, to the line's start with Cmd" : "Delete a letter; a word with Ctrl",
    show: onMac ? ["Backspace", "Del", "Alt+Backspace", "Ctrl+Backspace"] : ["Backspace", "Del", "Ctrl+Backspace"],
    keys: ["Backspace", "Del", "Ctrl+Backspace", "Ctrl+Del"].concat(onMac ? ["Alt+Backspace", "Alt+Del"] : []) },
  { group: "typing", places: [], does: "In a box that asks \"when?\": confirm, or leave it", show: ["Enter", "Esc"], keys: [] },
  // A table being written moves by its cells (NoteEditor.tableKey, 2026-12-09).
  { group: "typing", places: ["note"], does: "In a table being written: the next cell, the one before, the same cell a row down (on the last row, a new one)", show: ["Tab", "Shift+Tab", "Enter"], keys: [] },
  // Every list in the page answers to the same few keys (2026-11-25, the
  // keyboard pass): the dashboard, the files, a paper's marks, the export,
  // settings and its sheets. The sidebar's lists keep ↑↓ only, since a
  // letter there finds a project.
  { group: "page", places: [], does: "In every list: ↑↓ or j k a row, Home and End the first and last, ? these keys", show: ["Up", "Down", "J", "K", "Home", "End", "?"], keys: [] },
  // Settings' longer lists a few rows at a time (2026-11-28, the settings
  // pass), as the switcher and the export go a screenful.
  { group: "settings", places: ["settings", "notebook", "autonomy", "folders", "checkin"], does: "In settings and its sheets: a few rows up or down", show: ["PgUp", "PgDn"], keys: ["PgUp", "PgDn"] },
  { group: "settings", places: ["checkin"], does: "In the check-in: the picked line's answer, 1 to 7, then on to the next line", show: ["1", "7"], keys: ["1", "2", "3", "4", "5", "6", "7"] }
]

// ------------------------------------------------------------ keys

var SHIFT = 0x02000000, CTRL = 0x04000000, ALT = 0x08000000, META = 0x10000000

var named = {
  0x01000000: "Esc", 0x01000001: "Tab", 0x01000003: "Backspace", 0x01000004: "Enter", 0x01000005: "Enter",
  0x01000006: "Ins", 0x01000007: "Del", 0x01000010: "Home", 0x01000011: "End",
  0x01000012: "Left", 0x01000013: "Up", 0x01000014: "Right", 0x01000015: "Down",
  0x01000016: "PgUp", 0x01000017: "PgDn", 0x01000055: "Menu", 0x20: "Space", 0x2b: "Plus"
}
// What a hand-written keys.json may say, beyond the canonical names.
var aliases = {
  escape: "Esc", "return": "Enter", backtab: "Tab", "delete": "Del", insert: "Ins",
  pageup: "PgUp", pagedown: "PgDn", pgdown: "PgDn", up: "Up", down: "Down", left: "Left", right: "Right",
  esc: "Esc", enter: "Enter", tab: "Tab", backspace: "Backspace", del: "Del", ins: "Ins",
  home: "Home", end: "End", pgup: "PgUp", pgdn: "PgDn", space: "Space", plus: "Plus", menu: "Menu"
}
// A dead key (US-International's ` ' ~ ^ ", most European layouts' ^ and
// ´) is the character it prints: with Ctrl held it composes nothing, and
// Ctrl+` has to be Ctrl+` on every keyboard that has a backtick.
var dead = { 0x01001250: "`", 0x01001251: "'", 0x01001252: "^", 0x01001253: "~", 0x01001257: "\"" }
// A modifier on its own is not a key yet.
// (Not the Menu key, 0x01000055: it opens the mouse's menu.)
var lone = { 0x01000020: 1, 0x01000021: 1, 0x01000022: 1, 0x01000023: 1, 0x01000024: 1, 0x01000025: 1,
  0x01000053: 1, 0x01000054: 1, 0x01000056: 1, 0x01000057: 1, 0x01001103: 1, 0x01ffffff: 1 }

// A letter's capital, as keys are written; ß has none of one letter ("SS"),
// and stays ß, so a German keyboard's ß key is a key like any other.
function upper(ch) {
  var up = ch.toUpperCase()
  return up.length === 1 ? up : ch
}

function isSymbol(name) {
  return name === "Plus" || (name.length === 1 && name.toUpperCase() === name.toLowerCase())
}

function compose(ctrl, alt, shift, meta, name) {
  if (isSymbol(name)) shift = false
  return (ctrl ? "Ctrl+" : "") + (alt ? "Alt+" : "") + (shift ? "Shift+" : "") + (meta ? "Super+" : "") + name
}

// The key a key event is, written as above; "" while only modifiers are
// down.
function fromEvent(event) {
  var k = event.key, m = event.modifiers
  if (lone[k]) return ""
  var shift = !!(m & SHIFT)
  var name
  if (k === 0x01000002) { name = "Tab"; shift = true }            // Backtab is Shift+Tab
  else if (named[k] !== undefined) name = named[k]
  else if (dead[k] !== undefined) name = dead[k]
  else if (k >= 0x01000030 && k <= 0x01000047) name = "F" + (k - 0x01000030 + 1)
  else if (k > 0x20 && k < 0x01000000) name = upper(String.fromCharCode(k))
  else return ""
  return compose(!!(m & CTRL), !!(m & ALT), shift, !!(m & META), name)
}

// Any spelling of a key, written the one way; "" when it is not a key.
function canonical(s) {
  s = String(s || "").trim()
  if (s === "") return ""
  var parts = s.split("+")
  // "Ctrl++": the key is the plus.
  if (parts.length > 1 && parts[parts.length - 1] === "" ) { parts.pop(); parts[parts.length - 1] = "Plus" }
  var ctrl = false, alt = false, shift = false, meta = false
  for (var i = 0; i < parts.length - 1; i++) {
    var p = parts[i].trim().toLowerCase()
    if (p === "ctrl" || p === "control" || p === "cmd" || p === "command") ctrl = true
    else if (p === "alt" || p === "opt" || p === "option") alt = true
    else if (p === "shift") shift = true
    else if (p === "super" || p === "meta" || p === "win" || p === "mod") meta = true
    else return ""
  }
  var last = parts[parts.length - 1].trim()
  var name
  if (last.length === 1) name = upper(last)
  else if (aliases[last.toLowerCase()] !== undefined) name = aliases[last.toLowerCase()]
  else if (/^f([1-9]|1[0-9]|2[0-4])$/i.test(last)) name = last.toUpperCase()
  else return ""
  return compose(ctrl, alt, shift, meta, name)
}

// A key that types a character rather than being a key (2026-11-29, the
// Mac pass): no Ctrl, Alt or Super; on Windows Ctrl and Alt together with
// a character, which is AltGr (@, \, [, { on a German keyboard); on a Mac
// Option with a character, as Option is how a Mac types what the keys do
// not show (# on a British keyboard, [ ] | { } @ on a German one, – and
// … on any). Cmd (Qt's Ctrl) and Control (Qt's Meta) never type.
function types(event, mac) {
  var m = event.modifiers & (CTRL | ALT | META)
  var t = event.text || ""
  var printable = t.length >= 1 && t >= " " && t !== "\u007f"
  if (m === 0) return true
  if (!printable) return false
  if (mac === undefined ? onMac : mac) return m === ALT
  return m === (CTRL | ALT)
}

// A key typed into the sheet's search, in the words the sheet shows: on a
// Mac "cmd" is Qt's Ctrl and "ctrl" the Control key (Qt's Super), as
// `show` names them, so "ctrl+opt+=" finds what is shown Ctrl+Opt+=.
function typedKey(s) {
  if (!onMac) return canonical(s)
  var parts = String(s || "").split("+").map(function (p, i, all) {
    if (i === all.length - 1) return p
    var w = p.trim().toLowerCase()
    return w === "ctrl" || w === "control" || w === "⌃" ? "Super" : w === "cmd" || w === "command" || w === "⌘" ? "Ctrl" : p
  })
  return canonical(parts.join("+"))
}

// A key as the sheet and the hints show it.
var glyphs = { Up: "↑", Down: "↓", Left: "←", Right: "→", Plus: "+" }
function show(seq) {
  var parts = seq.split("+")
  var last = parts[parts.length - 1]
  if (glyphs[last]) last = glyphs[last]
  if (parts.length === 1 && last.length === 1) last = last.toLowerCase()   // a bare letter is the letter you type
  parts[parts.length - 1] = last
  // Windows calls Super its own key's name, and says it first: Win+Alt+=
  // (as agent/manual.py tells the agent). On macOS Qt maps Cmd to Ctrl, Opt
  // to Alt, and physical Ctrl to Super: show macOS's names (Cmd+T, Opt+↑,
  // Ctrl+Opt+=).
  var sup = parts.indexOf("Super")
  if (onWindows && sup >= 0 && sup < parts.length - 1) parts = ["Win"].concat(parts.slice(0, sup), parts.slice(sup + 1))
  else if (onMac && parts.length > 1) {
    var mods = parts.slice(0, -1), mapped = []
    if (mods.indexOf("Super") >= 0) mapped.push("Ctrl")
    if (mods.indexOf("Ctrl") >= 0) mapped.push("Cmd")
    if (mods.indexOf("Alt") >= 0) mapped.push("Opt")
    if (mods.indexOf("Shift") >= 0) mapped.push("Shift")
    parts = mapped.concat([last])
  }
  return parts.join("+")
}

// A Mac's Cmd+W: the window put away, as every Mac app closes one, with
// Longhand still in the menu bar (and on the overlay, the overlay). Only
// there: elsewhere the window is closed as the system closes windows.
// With a tab open beside the note it closes that tab first, as a
// browser's Cmd+W does (2026-12-09, Page.closeWindowKey).
if (onMac)
  actions.push({ id: "closeWindow", group: "page", places: ["any"], does: "Close the tab beside the note; with none open, put the page away (Longhand stays in the menu bar)", keys: ["Ctrl+W"], macOnly: true })

// ------------------------------------------------------------ state

var byId = {}
var omarchyKeys = {}   // id → the keys an action starts with on Omarchy (keyHere)
for (var a = 0; a < actions.length; a++) {
  var act = actions[a]
  for (var j = 0; j < act.keys.length; j++) act.keys[j] = canonical(act.keys[j])
  byId[act.id] = act
  if (!act.macOnly) omarchyKeys[act.id] = act.keys.slice()
}
if (onWindows) hostActions()
for (var f = 0; f < fixed.length; f++)
  for (var q = 0; q < fixed[f].keys.length; q++) fixed[f].keys[q] = canonical(fixed[f].keys[q])

// macOS keeps a few keys before the page hears them (2026-11-28, the Mac
// port). Qt calls Cmd "Ctrl" there and the Control key "Super", so Ctrl+H
// is Cmd+H, which hides the app from its menu; Cmd+` goes to its next
// window; F11 shows the desktop. On a Mac those actions take the Mac's own
// keys in their place: Cmd+Shift+H is Finder's Home, Ctrl+Cmd+F the Mac's
// full screen.
//
// And a Mac's text keys are its own everywhere text is written: Opt+←/→
// by word, Cmd+←/→ to the line's ends, Cmd+↑/↓ to the note's (macText,
// below). So what sat on them moves up a modifier, as a browser on a Mac
// goes between its tabs with Cmd+Opt+←/→: the panes, their width, the
// block's edges. Back and on are Cmd+[ and Cmd+], Safari's and Finder's.
var macDefaults = {
  today: ["Ctrl+Shift+H", "Alt+Home"],
  code: ["Ctrl+E"],
  pin: ["Ctrl+Super+F", "Ctrl+Alt+P"],
  paneLeft: ["Ctrl+Alt+Left"],
  paneRight: ["Ctrl+Alt+Right"],
  paneWider: ["Ctrl+Alt+Shift+Left"],
  paneNarrower: ["Ctrl+Alt+Shift+Right"],
  linkBack: ["Ctrl+["],
  // Cmd+W puts the page away on a Mac (closeWindow).
  besideClose: ["Ctrl+Shift+W"],
  tabNext: ["Super+Tab"],
  tabPrev: ["Super+Shift+Tab"],
  linkForward: ["Ctrl+]"],
  blockStart: ["Ctrl+Alt+Up"],
  blockEnd: ["Ctrl+Alt+Down"],
  selectBlockStart: ["Ctrl+Alt+Shift+Up"],
  selectBlockEnd: ["Ctrl+Alt+Shift+Down"],
  noteStart: ["Ctrl+Up", "Ctrl+Home"],
  noteEnd: ["Ctrl+Down", "Ctrl+End"],
  // Option with a letter, a digit or a symbol types on a Mac (`types`):
  // Opt+3 is # on a British keyboard, Opt+5…9 [ ] | { } on a German one.
  // The page's Alt keys that are characters move off it (2026-11-29); the
  // rest take Cmd beside Opt, which types nothing. A project is Control
  // and Option with its digit (2026-12-09, the review): Control and the
  // digit alone, its key until then, is Mission Control's switch to that
  // desktop once a Mac has several, and Cmd+Opt's digits are the panes'.
  projectKey: ["Alt+Super+1", "Alt+Super+2", "Alt+Super+3", "Alt+Super+4", "Alt+Super+5", "Alt+Super+6", "Alt+Super+7", "Alt+Super+8", "Alt+Super+9"],
  paneFlip: ["Ctrl+Alt+Z"],
  listZotero: ["Ctrl+Alt+O"],
  listCite: ["Ctrl+Alt+C"],
  listBrowser: ["Ctrl+Alt+B"],
  listScholar: ["Ctrl+Alt+G"],
  listCopyTitle: ["Ctrl+Alt+T"],
  dashLateToday: ["Ctrl+Alt+T"],
  listCopyDoi: ["Ctrl+Alt+I"],
  // Cmd+Opt+P is the window's pin there: the project's page takes Shift too.
  listPage: ["Ctrl+Alt+Shift+P"],
  listWeek: ["Ctrl+Alt+W"],
  listGetAll: ["Ctrl+Alt+A"],
  listAddPaper: ["Ctrl+Alt+N"],
  // ⌫ goes back in the sidebar: Cmd+⌫ archives, as it moves a file to the Trash in Finder.
  listArchive: ["Del", "Ctrl+Backspace"],
  openReply: ["Ctrl+Alt+R"],
  dayPrev: ["Ctrl+Alt+[", "Ctrl+PgUp"],
  dayNext: ["Ctrl+Alt+]", "Ctrl+PgDn"],
  dayHelpful: ["Ctrl+Alt+="],
  dayNotHelpful: ["Ctrl+Alt+-"],
  // F3 is Mission Control on a Mac's keyboard: the next match is Cmd+G, as
  // in every Mac app.
  findNext: ["Enter", "Down", "Ctrl+G"],
  findPrev: ["Shift+Enter", "Up", "Ctrl+Shift+G"]
}
// What macOS does with a key itself, for the sheet to refuse it there.
var macOwn = {
  "Ctrl+H": "hides Longhand",
  "Ctrl+Alt+H": "hides the other apps",
  "Ctrl+Q": "quits Longhand",
  "Ctrl+M": "puts the window in the Dock",
  "Ctrl+`": "goes to Longhand's next window",
  "Ctrl+Tab": "switches apps",
  "Ctrl+Space": "opens Spotlight",
  "Ctrl+Alt+Space": "searches in Finder",
  "Ctrl+Alt+Esc": "force quits apps",
  "Ctrl+Alt+D": "shows or hides the Dock",
  "Ctrl+Super+Q": "locks the screen",
  "Ctrl+Super+Space": "opens the emoji picker",
  "Ctrl+Shift+Q": "logs out",
  "F11": "shows the desktop",
  // The Control key is Super here (Qt's Meta), as the keys sheet spells it.
  "Super+Space": "selects the previous input source",
  "Alt+Super+Space": "selects the next input source",
  "Super+Left": "moves to the Space on the left",
  "Super+Right": "moves to the Space on the right",
  "Super+Up": "shows Mission Control",
  // Mission Control's "Switch to Desktop 1…9", once a Mac has several.
  "Super+1": "switches to desktop 1", "Super+2": "switches to desktop 2", "Super+3": "switches to desktop 3",
  "Super+4": "switches to desktop 4", "Super+5": "switches to desktop 5", "Super+6": "switches to desktop 6",
  "Super+7": "switches to desktop 7", "Super+8": "switches to desktop 8", "Super+9": "switches to desktop 9",
  "Super+Down": "shows the app's windows",
  // Not here: Cmd+Shift+3, 4, 5 (the screenshots). macOS takes them before
  // any app, so the sheet is never pressed them, and a Shift with a digit
  // is written as the digit (Ctrl+Shift+3 is Ctrl+3, the third pane's).
  "F3": "shows Mission Control",
  "F4": "opens Spotlight or Launchpad"
}
for (var mk in macDefaults)
  for (var mq = 0; mq < macDefaults[mk].length; mq++) macDefaults[mk][mq] = canonical(macDefaults[mk][mq])
var macOwnKeys = {}
for (var mo in macOwn) macOwnKeys[canonical(mo)] = macOwn[mo]
if (onMac)
  for (var md in macDefaults) if (byId[md]) byId[md].keys = macDefaults[md].slice()

// A key in the note's text, in the words the note's editor reads it in
// (NoteEditor.key): there Ctrl+←/→ is a word, Home/End a line's ends,
// Ctrl+Shift+Home/End the note's. On a Mac (or with `mac`) the Mac's own
// keys are given in those words — Opt+←/→ and Opt+⌫ by word, Cmd+←/→ to
// the line's ends, Cmd+Shift+↑/↓ selecting to the note's — as an object
// that stands in for the event; any other key is the event itself.
// Cmd+↑/↓ alone are the actions noteStart and noteEnd (macDefaults).
var LEFT = 0x01000012, UP = 0x01000013, RIGHT = 0x01000014, DOWN = 0x01000015
var HOME = 0x01000010, END = 0x01000011, BACKSPACE = 0x01000003, DELETE = 0x01000007
var KEY_A = 0x41, KEY_B = 0x42, KEY_D = 0x44, KEY_E = 0x45, KEY_F = 0x46, KEY_H = 0x48, KEY_K = 0x4b, KEY_N = 0x4e, KEY_P = 0x50
function macText(event, mac) {
  if (!(mac === undefined ? onMac : mac)) return event
  var k = event.key, m = event.modifiers
  var cmd = !!(m & CTRL), opt = !!(m & ALT), ctl = !!(m & META), shift = m & SHIFT
  // The Control key's letters, as every Mac text field has them (Cocoa's
  // own Emacs keys): ⌃N ⌃P a line down and up, across the note's lines,
  // which are fields of their own; ⌃F ⌃B a character on and back; ⌃A ⌃E
  // the line's ends (these four with Shift, selecting); ⌃H ⌃D a character
  // back and on; ⌃K the rest of the line (at its end, the next line
  // joined). `control`: what the note leaves to its field is done by the
  // note (NoteEditor.key), for the field was pressed a letter.
  if (ctl && !cmd && !opt) {
    var moves = {}
    moves[KEY_N] = DOWN; moves[KEY_P] = UP; moves[KEY_F] = RIGHT; moves[KEY_B] = LEFT
    moves[KEY_A] = HOME; moves[KEY_E] = END
    var base = { text: "", isAutoRepeat: !!event.isAutoRepeat, count: 1, accepted: false, macFrom: event }
    function as(key, mods, lineDelete) {
      var out = { key: key, modifiers: (m & ~(META | SHIFT)) | mods, lineDelete: !!lineDelete, control: true }
      for (var b in base) out[b] = base[b]
      return out
    }
    if (moves[k] !== undefined && !(shift && (k === KEY_N || k === KEY_P))) return as(moves[k], shift)
    if (!shift && k === KEY_H) return as(BACKSPACE, 0)
    if (!shift && k === KEY_D) return as(DELETE, 0)
    if (!shift && k === KEY_K) return as(DELETE, 0, true)
    return event
  }
  if (ctl || (cmd && opt)) return event
  var key = k, mods = -1
  if (opt && (k === LEFT || k === RIGHT || k === BACKSPACE || k === DELETE)) mods = CTRL | shift
  else if (cmd && (k === LEFT || k === RIGHT)) { key = k === LEFT ? HOME : END; mods = shift }
  else if (cmd && shift && (k === UP || k === DOWN)) { key = k === UP ? HOME : END; mods = CTRL | SHIFT }
  // Cmd+⌫ to the line's start, Cmd+Del (Fn+Cmd+⌫) to its end, as every
  // Mac text has them: plain keys, `lineDelete` telling the note to take
  // the line's part (NoteEditor.key); at the line's edge, they join lines.
  else if (cmd && !shift && (k === BACKSPACE || k === DELETE)) mods = 0
  if (mods < 0) return event
  return { key: key, modifiers: (m & ~(CTRL | ALT | SHIFT)) | mods, text: "", isAutoRepeat: !!event.isAutoRepeat,
           count: 1, accepted: false, macFrom: event, lineDelete: cmd && !shift && (k === BACKSPACE || k === DELETE) }
}

var changed = {}   // id → [keys], only what differs from the action's own

function defaults(id) { return byId[id] ? byId[id].keys.slice() : [] }

function keysOf(id) {
  if (changed[id] !== undefined) return changed[id]
  return byId[id] ? byId[id].keys : []
}

function isChanged(id) { return changed[id] !== undefined }

function hit(event, id) {
  var s = fromEvent(event)
  if (s === "") return false
  var ks = keysOf(id)
  if (ks.indexOf(s) < 0) {
    // A digit key in a chord (chordDigit): its digit, when what it types
    // is no key of an action of every place.
    var d = chordDigit(event, s)
    if (d === "" || ks.indexOf(d) < 0 || boundAnywhere(s)) return false
  }
  byKey[id] = (byKey[id] || 0) + 1
  return true
}

// On a French (AZERTY) keyboard the digit row types & é " ' ( - è _ ç à
// (a Mac's § for 6 and ! for 8), the digits only with Shift: Ctrl+1 comes
// as Ctrl+&. In a chord with Ctrl, Alt or Super it is read as its digit
// too, unless an action has that key itself (Ctrl+- zooms out).
var digitRow = { "&": "1", "É": "2", "\"": "3", "'": "4", "(": "5", "-": "6", "§": "6", "È": "7", "_": "8", "!": "8", "Ç": "9", "À": "0" }
function digitReading(s) {
  var parts = String(s).split("+")
  var last = parts.pop()
  if (digitRow[last] === undefined || !parts.some(function (m) { return m === "Ctrl" || m === "Alt" || m === "Super" })) return ""
  return canonical(parts.concat([digitRow[last]]).join("+"))
}
// A key an action of every place has (Ctrl+- zooms out) is never read as
// a digit. One kept for some places only (Alt+- rates an answer in the
// agent's pane) is read there first, and is a digit everywhere else
// (2026-12-09, the review: Alt+- had taken Alt+6 from a French keyboard).
function boundAnywhere(s) {
  for (var id in byId) if (byId[id].places.indexOf("any") >= 0 && keysOf(id).indexOf(s) >= 0) return true
  return false
}
// The digit of a digit key held with Ctrl, Alt or Super, whatever it
// types (2026-12-09, the review). Read from where the key sits, its scan
// code (2–11 on Windows, 10–19 on Linux), so it is right on every layout:
// on Windows a layout's AltGr is Ctrl+Alt, and Ctrl+Alt+3 came as
// Ctrl+Alt+³ on a German keyboard and Ctrl+Alt+# on a French one. A Mac
// gives no scan code; there the French digit row is read (digitRow). No
// digit with Shift, and none in a box where the key types: there AltGr+3
// is how a French keyboard writes #, and Ctrl+Alt cannot be told from it
// (docs/navigation.md, AltGr). The page says what a box is (useBox).
var inBox = function () { return true }
function useBox(f) { inBox = f }
function chordDigit(event, s) {
  var code = event.nativeScanCode || 0
  if (onMac || code === 0) return digitReading(s)
  var base = onWindows ? 2 : 10
  if (code < base || code > base + 9 || (event.modifiers & SHIFT)) return ""
  var parts = String(s).split("+")
  if (/^[0-9]$/.test(parts.pop())) return ""
  if (!parts.some(function (m) { return m === "Ctrl" || m === "Alt" || m === "Super" })) return ""
  if (types(event) && inBox()) return ""
  return canonical(parts.concat([String((code - base + 1) % 10)]).join("+"))
}
// The digit a key event stands for (0–9; -1 for none): a digit key, or a
// digit key in a chord whatever it types (chordDigit).
function digitOf(event) {
  var s = fromEvent(event)
  var last = s.split("+").pop()
  if (/^[0-9]$/.test(last)) return parseInt(last, 10)
  var d = chordDigit(event, s)
  return d === "" ? -1 : parseInt(d.split("+").pop(), 10)
}

// How often each action came by its key since the page last asked, so a
// key the student already uses is not named to them again (docs/hints.md,
// C). Taken, and cleared, by the page.
var byKey = {}
function takeUses() { var u = byKey; byKey = {}; return u }

// The first key of an action, for a hint ("" when it has none).
function label(id) {
  var ks = keysOf(id)
  return ks.length > 0 ? show(ks[0]) : "—"
}

// A place as the sheet says it, with the key that opens it as it is now
// (moved, or a Mac's).
function placeName(p) {
  if (p === "switcher") return places.switcher + " (" + label("switcher") + ")"
  if (p === "themeEdit") return places.themeEdit.replace(/\)$/, ", " + label("themeMake") + ")")
  return places[p]
}

// A key as the notes of a release write it (CHANGELOG.md, What's new):
// Omarchy's, as the page starts. When it is an action's own key there,
// that action's key here, as this person has it (a Mac's, or one moved);
// anything else as written. Bare keys are the same everywhere.
function keyHere(written) {
  var c = canonical(written)
  if (c === "" || c.indexOf("+") < 0) return written
  var found = ""
  for (var id in omarchyKeys) {
    var at = omarchyKeys[id].indexOf(c)
    if (at < 0) continue
    var ks = keysOf(id)
    var k = ks.indexOf(c) >= 0 ? c : ks.length === 0 ? "" : ks[Math.min(at, ks.length - 1)]
    if (k === "") continue
    // Two actions with that key moved apart: said as written, in this
    // system's words.
    if (found !== "" && found !== k) return show(c)
    found = k
  }
  return found === "" ? written : show(found)
}

function same(a, b) {
  if (a.length !== b.length) return false
  for (var i = 0; i < a.length; i++) if (a[i] !== b[i]) return false
  return true
}

function set(id, ks) {
  if (!byId[id]) return
  var clean = []
  for (var i = 0; i < ks.length; i++) {
    var c = canonical(ks[i])
    if (c !== "" && clean.indexOf(c) < 0) clean.push(c)
  }
  if (same(clean, byId[id].keys)) delete changed[id]
  else changed[id] = clean
}


// keys.json, read: anything unknown or unreadable is left out, never an
// error — a typo in the file costs that one line, not the page's keys.
function load(obj) {
  changed = {}
  if (!obj || typeof obj !== "object") return
  for (var id in obj) {
    if (!byId[id]) continue
    var v = obj[id]
    if (typeof v === "string") v = [v]
    if (!Array.isArray(v)) continue
    set(id, v)
  }
}

// keys.json, written: only what was changed.
function save() {
  var out = {}
  for (var id in changed) out[id] = changed[id]
  return out
}

// ------------------------------------------------------------ checking a new key

function overlaps(pa, pb) {
  for (var i = 0; i < pa.length; i++) {
    if (pa[i] === "any") return true
    for (var j = 0; j < pb.length; j++) if (pb[j] === "any" || pb[j] === pa[i]) return true
  }
  return false
}

// `projectKey` is a nine-key family (Alt+1…Alt+9): moving it moves all nine
// digits together, and its key must end in a digit 1–9 so `projectByKey`
// always knows which project was meant.
function digitFamily(seq) {
  var parts = seq.split("+")
  var last = parts[parts.length - 1]
  if (!/^[1-9]$/.test(last)) return null
  var prefix = parts.slice(0, -1).join("+")
  prefix = prefix ? prefix + "+" : ""
  var out = []
  for (var d = 1; d <= 9; d++) out.push(prefix + d)
  return out
}

// The key that reaches the n-th project (1–9), as shown; "" when none does.
function projectKeyLabel(n) {
  var ks = keysOf("projectKey")
  for (var i = 0; i < ks.length; i++) if (/[1-9]$/.test(ks[i]) && ks[i].slice(-1) === String(n)) return show(ks[i])
  return ""
}

// Nine digits under one modifier ("Alt+1"…"Alt+9") draw as one pill
// ("Alt+1…9") instead of nine that squeeze the row's words.
function displayKeys(ks) {
  if (ks.length === 9) {
    var fam = digitFamily(ks[0])
    if (fam && same(ks, fam)) return [show(ks[0]) + "…9"]
  }
  return ks.map(show)
}

function norm(s) {
  return String(s || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
}

// Can `seq` go on action `id`? { ok, reason, taken: [ids already on it] }.
// A letter, a digit or Space alone stays a letter where you type; the text
// field's own keys stay its own. Another action on the same key in the
// same place is not refused — it is `taken`, for the sheet to ask about.
function check(id, seq) {
  var act = byId[id]
  if (!act || seq === "") return { ok: false, reason: "", taken: [] }
  var seqs = [seq]
  if (id === "projectKey") {
    var fam = digitFamily(seq)
    if (!fam) return { ok: false, reason: "project keys end in a digit 1–9 (" + (onMac ? "Ctrl+Opt+1…9" : "Alt+1…9, Ctrl+Alt+1…9") + ")", taken: [] }
    seqs = fam
  }
  var taken = []
  for (var s = 0; s < seqs.length; s++) {
    var cur = seqs[s]
    if (onMac && macOwnKeys[cur] !== undefined)
      return { ok: false, reason: show(cur) + " is macOS's own: it " + macOwnKeys[cur], taken: [] }
    var parts = cur.split("+")
    // On a Mac, Option with a character types it, as Shift does.
    var mods = parts.slice(0, -1).filter(function (p) { return p !== "Shift" })
    var bare = parts.length === 1 || (parts.length === 2 && parts[0] === "Shift") || (onMac && mods.length === 1 && mods[0] === "Alt")
    var printable = parts[parts.length - 1].length === 1 || parts[parts.length - 1] === "Space" || parts[parts.length - 1] === "Plus"
    if (bare && printable) {
      for (var i = 0; i < act.places.length; i++) {
        var p = act.places[i]
        if (p === "any" || typing[p])
          return { ok: false, reason: show(cur) + " would be typed " + placeName(p) + (onMac ? " — add Cmd or Ctrl" : " — add Ctrl or Alt"), taken: [] }
      }
    }
    for (var f = 0; f < fixed.length; f++) {
      if (fixed[f].keys.indexOf(cur) < 0 || !overlaps(act.places, fixed[f].places)) continue
      var where = fixed[f].places.filter(function (p) { return act.places.indexOf(p) >= 0 || act.places.indexOf("any") >= 0 })[0]
      return { ok: false, reason: show(cur) + " is the text field's own " + placeName(where) + " (" + fixed[f].does.toLowerCase() + ")", taken: [] }
    }
    for (var a = 0; a < actions.length; a++) {
      var o = actions[a]
      if (o.id === id || !overlaps(act.places, o.places)) continue
      if (keysOf(o.id).indexOf(cur) >= 0 && taken.indexOf(o.id) < 0) taken.push(o.id)
    }
  }
  return { ok: true, reason: "", taken: taken }
}

// Give `seq` to `id`: in place of its keys, or beside them (`add`). Any
// action in the same place that had it lets it go.
function assign(id, seq, add) {
  var c = check(id, seq)
  if (!c.ok) return c
  var seqs = id === "projectKey" ? digitFamily(seq) : [seq]
  for (var i = 0; i < c.taken.length; i++) {
    var rest = keysOf(c.taken[i]).filter(function (k) { return seqs.indexOf(k) < 0 })
    set(c.taken[i], rest)
  }
  var ks = add ? keysOf(id).filter(function (k) { return seqs.indexOf(k) < 0 }).concat(seqs) : seqs
  set(id, ks)
  return c
}

// Leave `id` with no key at all (saved in keys.json as []).
function clear(id) {
  if (!byId[id]) return
  set(id, [])
}

// How many keys differ from their own, the page's and the system's together.
function countChanged(outside) {
  var n = Object.keys(changed).length
  if (outside && outside.owned && outside.actions) {
    for (var i = 0; i < outside.actions.length; i++) {
      var a = outside.actions[i]
      if (!same(a.keys || [], a.own || [])) n++
    }
  }
  return n
}

// Keys a text field acts on by itself and the editor has taken over. Once
// the student moves undo (say) elsewhere, the old key must do nothing
// rather than reach the field's own undo, which knows nothing of the
// note's history.
var fieldOwn = ["Ctrl+Z", "Ctrl+Shift+Z", "Ctrl+Y", "Ctrl+Home", "Ctrl+End"]
function fieldWouldTake(event) { return fieldOwn.indexOf(fromEvent(event)) >= 0 }

// Back to the action's own keys. One another action took meanwhile comes
// back too, so no key is ever on two things in one place. Returns the ids
// it took from.
function reset(id) {
  delete changed[id]
  var from = []
  var own = defaults(id)
  for (var i = 0; i < own.length; i++) {
    var c = check(id, own[i])
    for (var t = 0; t < c.taken.length; t++) {
      set(c.taken[t], keysOf(c.taken[t]).filter(function (k) { return k !== own[i] }))
      if (from.indexOf(c.taken[t]) < 0) from.push(c.taken[t])
    }
  }
  return from
}

function does(id) { return byId[id] ? byId[id].does : id }

// The sheet's rows, in group order: a heading, then the actions and the
// fixed keys of that group. `filter` keeps the rows whose words or keys
// hold every word typed (accents aside). `outside`: the keys that reach the
// page from Hyprland, as hyprkeys.py's state says them ({ owned, actions:
// [{ id, does, keys, own }] }); movable once the page keeps them (`owned`).
function rows(filter, outside) {
  var raw = String(filter || "").trim()
  var words = raw === "" ? [] : norm(raw).split(/\s+/).filter(function (w) { return w !== "" })
  var wantKey = raw.indexOf("+") > 0 ? typedKey(raw) : ""   // "super+alt+k" finds Alt+Super+K
  function keep(text, ks, extra) {
    if (words.length === 0) return true
    if (wantKey !== "") {
      for (var k = 0; k < ks.length; k++) if (canonical(ks[k]) === wantKey) return true
    }
    var parts = [text, extra || ""]
    var shown = displayKeys(ks)
    for (var i = 0; i < ks.length; i++) { parts.push(ks[i]); parts.push(show(ks[i])) }
    for (var j = 0; j < shown.length; j++) parts.push(shown[j])
    var hay = norm(parts.join(" "))
    for (var w = 0; w < words.length; w++) {
      var word = words[w]
      if (hay.indexOf(word) >= 0) continue
      var wk = word.indexOf("+") > 0 ? typedKey(word) : ""
      var matched = false
      if (wk !== "") {
        for (var m = 0; m < ks.length; m++) if (canonical(ks[m]) === wk) { matched = true; break }
      }
      if (!matched) return false
    }
    return true
  }
  var out = []
  for (var g = 0; g < groups.length; g++) {
    var gid = groups[g].id
    var items = []
    for (var a = 0; a < actions.length; a++) {
      var act = actions[a]
      if (act.group !== gid) continue
      var ks = keysOf(act.id)
      var where = act.places.map(placeName).join(", ")
      var ch = isChanged(act.id)
      var stateWords = (ch ? "moved changed" : "") + (ks.length === 0 ? " no key unbound" : "")
      if (!keep(act.does + " " + groups[g].title + " " + where, ks, stateWords)) continue
      items.push({ kind: "action", group: gid, id: act.id, does: act.does, keys: displayKeys(ks),
                   own: displayKeys(act.keys), changed: ch, where: where })
    }
    for (var f = 0; f < fixed.length; f++) {
      var fx = fixed[f]
      if (fx.group !== gid || fx.show.length === 0 || !keep(fx.does + " " + groups[g].title, fx.show, "")) continue
      items.push({ kind: "fixed", group: gid, id: "", does: fx.does, keys: fx.show.map(show), own: [], changed: false, where: "" })
    }
    if (gid === "system" && outside) {
      var os = outside.actions || []
      var shown = []
      for (var o = 0; o < os.length; o++) {
        var och = outside.owned && !same(os[o].keys, os[o].own)
        var osWords = systemName + (och ? " moved changed" : "") + (os[o].keys.length === 0 ? " no key unbound" : "")
        if (!keep(os[o].does + " " + groups[g].title, os[o].keys, osWords)) continue
        shown.push({ kind: outside.owned ? "hypr" : "fixed", group: gid, id: "hypr:" + os[o].id, does: os[o].does,
                     keys: os[o].keys.map(show), raw: os[o].keys, own: os[o].own, ownShown: os[o].own.map(show),
                     changed: och, where: systemName })
      }
      // Until the student lets the page keep them, they are listed as
      // Hyprland's, under the one row that offers to.
      if (!outside.owned && shown.length > 0)
        items.push({ kind: "offer", group: gid, id: "hypr:adopt", does: "Let the page keep these keys, to move them here", keys: [], own: [], changed: false, where: systemName })
      items = items.concat(shown)
    }
    if (items.length === 0) continue
    out.push({ kind: "head", group: gid, id: "", does: groups[g].title, keys: [], own: [], changed: false, where: "" })
    out = out.concat(items)
  }
  return out
}
