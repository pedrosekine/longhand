// Say — what a dashboard row says (moved out of Page.qml on 2026-10-30,
// the split's second pass; `tests/tst_say.qml` holds it). Words only: no
// state of the page's, which comes in as arguments — the projects, for a
// course's name, and `now`, for how far off a date is (the moment it is
// asked, when not given).
.pragma library
.import "Task.js" as Task

// What a row says. The title is the words alone: the dates and the
// priority a line carries are drawn as marks, so the metadata is on disk
// and quiet on screen.
function taskTitle(t) { return t.title !== undefined && t.title !== "" ? t.title : t.text }

// Priority is a mark beside the box, not a word in the row: ▲ for the
// high one, ▽ for the low, nothing for the rest.
function taskMark(t) {
  if (!t || t.priority === undefined || t.priority === 0) return ""
  return t.priority >= 1 ? "▲" : "▽"
}

// A course's own name, from its tag. The sidebar reads the curriculum for
// them; a tag the list does not know stays a tag. (Not `projectName` —
// that is the open project's own name, a property of the sidebar.)
function courseName(tag, projects) {
  for (var i = 0; i < projects.length; i++)
    if (projects[i].tag === tag) return projects[i].name || tag
  return tag
}

// A course for a row that has no heading path to fall back on.
function courseLabel(tag, projects) {
  if (!tag) return ""
  var name = courseName(tag, projects)
  return name === tag ? "#" + tag : name
}

// Whether the headings above a box are its own course's. By the convention
// in use (`# Course #tag`) they are — unless the heading that claims the
// box carries another course's tag: a #thesis box written inside #dtm's
// section sits under #dtm's headings, and putting the thesis's name over
// them names a section that does not exist (2026-11-03).
function inOwnCourse(t, project) {
  return !t.claimed || String(t.claimed).toLowerCase() === String(project || "").toLowerCase()
}

// Where it came from, under the words: the course in full, then the
// section it was written in, then how long ago. The line that makes
// "draft the intro" mean something again three days later. The dates are
// not in here — they are pills, as they are in the note.
function taskWhere(t, under, projects) {
  var path = (t.path || []).slice()
  var full = t.project ? courseName(t.project, projects) : ""
  // Written inside another course's section: the course, then where.
  var course = t.project && !inOwnCourse(t, t.project) ? courseLabel(t.project, projects) : ""
  if (course !== "") {
    if (under !== undefined && (course === under || full === under)) course = ""
  // The first heading is the course itself by the convention in use, so
  // its full name belongs there when the list knows it.
  } else if (full !== "" && full !== t.project) {
    if (path.length > 0) path[0] = full
    else path = [full]
  } else if (path.length === 0 && t.project) {
    path = ["#" + t.project]
  }
  // Under a band that already names the course, the course is noise.
  if (under !== undefined && under !== "" && path.length > 0 && path[0] === under) path.shift()
  var bits = []
  if (course !== "") bits.push(course)
  if (path.length > 0) bits.push((course !== "" ? "in " : "") + path.join(" › "))
  bits.push(sayAge(t.age))
  if (t.details > 0) bits.push(t.details === 1 ? "1 line of detail" : t.details + " lines of detail")
  var life = sayLife(t)
  if (life !== "") bits.push(life)
  return bits.join("   ·   ")
}

// The silence clock, said only when it matters: through the last quarter
// of a box's life, and once it is away. Nothing goes without first being
// shown as about to (agent/lifespan.py).
function sayLife(t) {
  if (t.away === "shelved") return "put aside"
  if (t.away === "quiet") return "gone quiet"
  if (!t.warn) return ""
  return t.left === 1 ? "goes quiet tomorrow" : "goes quiet in " + t.left + " days"
}

// The month a row falls in, for the band above it.
function monthLabel(ms, now) {
  var d = new Date(ms)
  return Qt.formatDate(d, d.getFullYear() === (now || new Date()).getFullYear() ? "MMMM" : "MMMM yyyy")
}

function taskMs(t) {
  var iso = t.when || t.due
  if (!iso) return 0
  var p = iso.split(" ")[0].split("-")
  return new Date(parseInt(p[0], 10), parseInt(p[1], 10) - 1, parseInt(p[2], 10)).getTime()
}

function sayDate(iso, now) {
  if (!iso) return ""
  var parts = iso.split(" ")
  var ymd = parts[0].split("-")
  var d = new Date(parseInt(ymd[0], 10), parseInt(ymd[1], 10) - 1, parseInt(ymd[2], 10))
  var today = now ? new Date(now.getTime()) : new Date()
  today.setHours(0, 0, 0, 0)
  var days = Math.round((d.getTime() - today.getTime()) / 86400000)
  var say = days === 0 ? "today" : days === 1 ? "tomorrow" : days === -1 ? "yesterday"
    : days < 0 ? Math.abs(days) + " days late"
    : Qt.formatDate(d, d.getFullYear() !== today.getFullYear() ? "ddd d MMM yyyy" : "ddd d MMM")
  return say + (parts[1] && parts[1] !== "23:59" ? " " + parts[1] : "")
}

// A deadline's day on its pill: "due today", "due Fri 20 Nov", or how late
// it is — said beside a do-date ("do tomorrow"), the two must not read
// alike (2026-11-18, the UX evaluation's F4: "do today" beside "today").
function sayDue(iso, now) {
  var s = sayDate(iso, now)
  return /late/.test(s) ? s : "due " + s
}

// A box's do-date on its pill: "do today", "do Fri 20 Nov" — and one
// gone by says when it was meant for, never that it is late (2026-11-27:
// it read "do 3 days late"). Late is for what is owed.
function sayDo(iso, now) {
  var s = sayDate(iso, now)
  return "do " + s.replace(/^(\d+) days late/, "$1 days ago")
}

// A project's next session in the sidebar and the switcher: "now · until
// 12:15 · Gold", "today 13:15 · Gold", "Wed 10:45 · Seminar Room 1",
// "30 Nov · Paris". The day is counted from `now`, so the page asks again
// when the day turns (2026-11-23: a page left open overnight said
// "tomorrow" all the next day).
function saySession(n, now) {
  if (!n) return ""
  if (n.now) return "now · until " + Qt.formatTime(new Date(n.end), "HH:mm") + (n.room ? " · " + n.room : "")
  var at = new Date(n.at)
  var today = now ? new Date(now.getTime()) : new Date()
  today.setHours(0, 0, 0, 0)
  var days = Math.round((new Date(at.getFullYear(), at.getMonth(), at.getDate()).getTime() - today.getTime()) / 86400000)
  var when = days === 0 ? "today " + Qt.formatTime(at, "HH:mm")
    : days === 1 ? "tomorrow " + Qt.formatTime(at, "HH:mm")
    : days > 1 && days < 7 ? Qt.formatDateTime(at, "ddd HH:mm") : Qt.formatDate(at, "d MMM")
  return when + (n.room ? " · " + n.room : "")
}

function sayAge(age) {
  return age === 0 ? "written today" : age === 1 ? "written yesterday" : "written " + age + " days ago"
}

// An open deadline a fortnight past its date steps aside (longhand-check);
// the days it has left, through the last four of them, else 0.
function asideIn(d, now) {
  if (d.status !== "open") return 0
  var left = Math.ceil(((d.due + 14 * 86400) * 1000 - (now ? now.getTime() : Date.now())) / 86400000)
  return left > 0 && left <= 4 ? left : 0
}

// A row's kind: a question, something the agent did and tells (told), or
// something it proposes.
function askKind(x) { return x.told ? "told" : x.kind === "question" ? "question" : "proposal" }

// A document waiting to be filed, as it is now: where it is, its pages,
// its size, what made it (2026-12-10: three cards read "Chapter 2" alike,
// and only opening each said they were the student's own test exports).
// The dashboard's foot says it for the row the keys are on.
function fileFrom(x) {
  var bits = [x.place || String(x.filed || x.src || "").split(/[\\/]/).pop()]
  if (x.pages > 0) bits.push(x.pages + (x.pages === 1 ? " page" : " pages"))
  if (x.size > 0) bits.push(sizeWord(x.size))
  if (x.made) bits.push(x.made)
  return bits.filter(function (b) { return b !== "" }).join("  ·  ")
}
function sizeWord(n) {
  return n < 1048576 ? Math.max(1, Math.round(n / 1024)) + " KB" : (n / 1048576).toFixed(1).replace(/\.0$/, "") + " MB"
}

// What a proposal or a told row says, by its kind.
function sayAsk(x, under, now) {
  var what = x.kind === "do-date" ? "do " + sayDate(x.date, now) + (under ? "" : " · " + (x.title || ""))
    : x.kind === "file" ? "file “" + x.name.replace(/\.pdf$/, "") + "” in " + (x.title || x.project)
    : x.kind === "deadline" ? "deadline: " + x.title + " · 📅 " + sayDate(x.date, now)
    : x.kind === "project" ? "make it a project: " + x.title + " #" + x.project
    : x.kind === "priority" ? "priority " + (x.priority === 2 ? "▲ high" : x.priority === 1 ? "medium" : "▽ low")
      + (under ? "" : " · " + x.title)
    : x.kind === "steps" ? "steps: " + x.steps.join(" · ")
    : x.kind === "drop" ? "drop it?" + (under ? "" : " · " + x.title)
    : x.kind === "done" ? (x.auto || x.told ? "ticked" : "looks done — tick it?") + (under ? "" : " · " + x.title)
    : x.kind === "task" ? "new task: " + x.title + (x.project ? " #" + x.project : "")
    : x.kind === "move" ? "move " + (under ? "its deadline" : "“" + x.title + "”") + " to " + sayDate(x.date, now)
    : x.kind === "undone" ? "reopened" + (under ? "" : " · " + x.title)
    : x.title || ""
  // "ticked" and "reopened" say already that it was done (2026-12-09: a
  // box the agent reopened read "done: reopened").
  return x.told && x.kind !== "done" && x.kind !== "undone" ? "done: " + what : what
}

// A deadline row's second line: where its line is (`t`, the task that
// stands for it, if any), where it came from (`origin`, the ledger's), how
// it moved (`moves`, its due dates' history), how much is written under it.
function deadlineWhere(d, t, projects, origin, moves, now) {
  var bits = []
  var place = t ? (t.path || []).slice() : []
  var full = d.project ? courseName(d.project, projects) : ""
  if (t && d.project && !inOwnCourse(t, d.project)) {
    // Its line is inside another course's section: the course, then where.
    bits.push(courseLabel(d.project, projects))
    if (place.length > 0) bits.push("in " + place.join(" › "))
  } else {
    if (full !== "" && full !== d.project && place.length > 0) place[0] = full
    if (place.length > 0) bits.push(place.join(" › "))
    else if (d.project) bits.push(courseLabel(d.project, projects))
  }
  if (d.status === "cancelled") bits.push("cancelled")
  else if (!t && d.link === "" && d.status === "open") bits.push("not in a note yet")
  var aside = asideIn(d, now)
  if (aside > 0) bits.push(aside === 1 ? "steps aside tomorrow" : "steps aside in " + aside + " days")
  if (d.status === "done" && d.grade !== "") bits.push("graded " + d.grade)
  if (origin && origin.origin === "agent") bits.push("from the agent" + (origin.rewritten ? " · rewritten by you" : ""))
  var h = moves
  if (h && h.moves > 0)
    bits.push("moved " + (h.moves === 1 ? "once" : h.moves === 2 ? "twice" : h.moves + " times")
              + (h.firstDue ? ", first due " + Qt.formatDate(new Date(h.firstDue * 1000), "d MMM") : ""))
  if (t && t.details > 0) bits.push(t.details === 1 ? "1 line of detail" : t.details + " lines of detail")
  return bits.join("   ·   ")
}

// ------------------------------------------------- a project's sections
//
// A project's list in the sidebar (2026-11-11): each section says what its
// tagged line says — the heading it was written under, unless that is the
// project's own name again — then when, then what it holds, as words and
// not as markdown. Until then the heading was never shown and a box read
// `- [x] … ✅ 2026-10-30`.

function _esc(s) {
  return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

function _tagRe(tag) {
  return new RegExp("(^|\\s)#" + String(tag).replace(/[^\w\/-]/g, "") + "(?![\\w\\/-])", "gi")
}

// Emphasis, highlights, code and links as their words.
function plainWords(text) {
  return String(text || "")
    .replace(/\[\[[^\]|]*\|([^\]]*)\]\]/g, "$1")
    .replace(/\[\[([^\]]*)\]\]/g, "$1")
    .replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/(\*\*|__)(.+?)\1/g, "$2")
    .replace(/\*([^*\s][^*]*?)\*/g, "$1")
    .replace(/~~(.+?)~~/g, "$1")
    .replace(/==(.+?)==/g, "$1")
    .replace(/`([^`]*)`/g, "$1")
    .replace(/\s+/g, " ").trim()
}

// One line of a note as plain words: a box as ○ (✓ done, ✗ cancelled) and
// its words without the dates, priority and block id it carries; a bullet,
// number or quote without its mark.
function plainLine(line) {
  var s = String(line || "")
  var box = Task.parse(s)
  if (!box) return plainWords(s.replace(/^\s*(?:>[ \t]?)*/, "").replace(/^\s*(?:[-*+]|\d+[.)])\s+/, ""))
  var words = box.text.replace(Task.ANCHOR_RE, "").replace(Task.TID_RE, "")
  Task.MARK_RE.lastIndex = 0
  var m = Task.MARK_RE.exec(words)
  if (m) words = words.slice(0, m.index)
  words = plainWords(words.replace(Task.FIELD_RE, " "))
  return (box.done ? "✓ " : box.cancelled ? "✗ " : "○ ") + words
}

// The section's tagged line, as written — "" when it only says the
// project again (`# Design Studio #studio`, `# #studio`), or when the
// section is the day's boxes and has no heading.
function sectionTitle(s, name) {
  if (!s || !s.heading) return ""
  var text = plainWords(s.heading)
  var bare = text.replace(_tagRe(s.tag || ""), "$1").replace(/\s+/g, " ").trim().toLowerCase()
  if (bare === "" || bare === String(name || "").toLowerCase() || bare === String(s.tag || "").toLowerCase()) return ""
  return text
}

// The same, ready for a styled Text: the project's own tag drawn quiet,
// since every row in the list has it.
function quietTag(text, tag, color) {
  var re = _tagRe(tag)
  return _esc(text).replace(re, function (all, lead) {
    return lead + '<font color="' + color + '">' + all.slice(lead.length) + "</font>"
  })
}

// What a section in the sidebar says under its heading: its first few
// sub-headings, without their tags, or the first lines of what it holds;
// the day's boxes, when it is those.
function sectionUnder(s) {
  if (s.boxes && s.boxes.length > 0)
    return s.boxes.map(function (b) { return plainLine("- [" + (b.state || " ") + "] " + b.text) }).join(" · ")
  if (s.sub && s.sub.length > 0) {
    var names = []
    for (var i = 0; i < s.sub.length && i < 4; i++) names.push(plainWords(s.sub[i].text.replace(/\s*#[\w\/-]+/g, "")))
    return names.join(" · ") + (s.sub.length > 4 ? " · +" + (s.sub.length - 4) : "")
  }
  return (s.preview || []).map(plainLine).filter(function (l) { return l !== "" }).join(" · ")
}

// Its boxes, counted in words: "1 open · 2 done".
function sectionCounts(s) {
  var bits = []
  if (s.open > 0) bits.push(s.open + " open")
  if (s.done > 0) bits.push(s.done + " done")
  return bits.join(" · ")
}

// Under the project's name: how much there is, and what is still open —
// its papers too (2026-11-28: a project of reading said nothing), and the
// questions still waiting in them.
function projectSummary(sections, papers) {
  var n = (sections || []).length
  var days = {}, open = 0, count = 0
  for (var i = 0; i < n; i++) {
    if (!days[sections[i].date]) { days[sections[i].date] = true; count++ }
    open += sections[i].open || 0
  }
  // A Zotero collection's papers with no PDF here count as papers too, and
  // what can be done with them is said (2026-12-06): "101 papers · 8 to
  // read · 14 to get · 79 references".
  var read = 0, asked = 0, here = 0, get = 0, refs = 0
  for (var k = 0; k < (papers || []).length; k++) {
    var p = papers[k]
    if (p.missing || p.kind === "document") continue
    read++
    asked += (p.questions || []).length
    if (p.pdf) here++
    else if (p.zotero && p.zotero.group === "get") get++
    else refs++
  }
  var bits = []
  if (n > 0) bits.push((n === 1 ? "1 section" : n + " sections") + (count < n ? " on " + count + " days" : ""))
  if (read > 0) bits.push(read === 1 ? "1 paper" : read + " papers")
  if (get + refs > 0) {
    bits.push(here + " to read")
    if (get > 0) bits.push(get + " to get")
    if (refs > 0) bits.push(refs === 1 ? "1 reference" : refs + " references")
  }
  if (open > 0) bits.push(open + " open")
  if (asked > 0) bits.push(asked === 1 ? "1 question" : asked + " questions")
  return bits.join(" · ")
}

// The list read again after an edit (2026-11-11): where the one picked
// before is now, so the highlight stays on it — by its day and heading,
// the nearest of those to where it was, since typing above it moves its
// line; else the nearest on its day. -1 when its day has none left.
function sameSection(sections, prev) {
  if (!prev) return -1
  var best = -1, bestHead = false, gap = 0
  for (var i = 0; i < (sections || []).length; i++) {
    var s = sections[i]
    if (s.date !== prev.date) continue
    var head = (s.heading || "") === (prev.heading || "")
    var d = Math.abs((s.line || 0) - (prev.line || 0))
    if (best < 0 || (head && !bestHead) || (head === bestHead && d < gap)) { best = i; bestHead = head; gap = d }
  }
  return best
}

// Privacy counts withheld by local code during a search or read: quiet
// reassurance under the turn that local rules held back private material.
function sayWithheld(w) {
  if (!w) return ""
  var names = {
    private: ["private", "private"],
    horizon: ["before the horizon", "before the horizon"],
    secret: ["secret", "secrets"],
    name: ["filtered by name", "filtered by name"],
    type: ["filtered by type", "filtered by type"],
    place: ["outside allowed folders", "outside allowed folders"],
    unread_pdfs: ["unread PDF", "unread PDFs"]
  }
  var keys = Object.keys(w).sort()
  var parts = []
  for (var i = 0; i < keys.length; i++) {
    var k = keys[i], n = Number(w[k] || 0)
    if (!n) continue
    var pair = names[k]
    parts.push(n + " " + (pair ? (n === 1 ? pair[0] : pair[1]) : k))
  }
  return parts.length > 0 ? parts.join(", ") + " held back" : ""
}

// What Enter does on a Zotero paper with no PDF here (2026-12-06), by what
// Zotero has for it (agent/zotero.py, `where`).
function zoteroOpen(state) {
  return state === "elsewhere" ? "Open it in Zotero, which downloads its PDF"
    : state === "lost" ? "Open where its PDF was saved from"
    : state === "doi" ? "Open its DOI in the browser"
    : state === "page" || state === "link" ? "Open it in the browser"
    : "Show it in Zotero"
}

// What "get all of To get" did, in one line (2026-12-08; getpdf.get_all's
// summary): what came first, then what waits for the person and why.
// "11 PDFs into Zotero and on the Shelf · 3 need your browser: Enter on
// each · 2 Zotero keeps on another computer: open them there".
function gotAll(s) {
  if (!s) return ""
  var n = function (k, one, many) { return s[k] === 1 ? one : s[k] + " " + many }
  var bits = []
  if (s.here > 0) bits.push(n("here", "1 PDF", "PDFs") + " into Zotero and on the Shelf")
  if (s.saved > 0) bits.push(n("saved", "1 PDF", "PDFs") + " saved beside " + (s.saved === 1 ? "its bibliography" : "their bibliography") + " and on the Shelf")
  if (s.browser > 0) bits.push(n("browser", "1 needs", "need") + " your browser: Enter on " + (s.browser === 1 ? "it" : "each"))
  if (s.unsure > 0) bits.push(n("unsure", "1 may not be", "may not be") + " the paper: Enter to say")
  if (s.elsewhere > 0) bits.push(s.elsewhere + " Zotero keeps on another computer: open " + (s.elsewhere === 1 ? "it" : "them") + " there")
  if (s.failed > 0) bits.push(n("failed", "1 not got", "not got"))
  return bits.length ? bits.join(" · ") : "nothing to get"
}
