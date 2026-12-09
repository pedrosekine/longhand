// ProjectView — what a project's view in the sidebar lists, and in what
// order (2026-11-16, the design study "readings and notes"; this week and
// its pages, 2026-11-21): one list, so writing and reading are seen
// together instead of one pushing the other off the bottom.
//
//   Project page  a row of its own: the whole project in one scroll (Alt+P)
//   OPEN          what needs the person: the open boxes of the project's
//                 sections, then the questions still waiting in its papers
//   THIS WEEK     its page first (Alt+W), then the sections and the days a
//                 paper was read this week, Monday to Sunday, newest first
//   Earlier       the days before this week, folded to one line that names
//                 its meetings
//   Shelf         the papers not begun, folded to one line
//   Files         the project's own documents, folded to one line
//
// Before, every day the project ever had was listed, so the list grew a
// row a day while the two pages that gather it were two grey lines.
//
// Words and order only, no state of the page's: the sections, the papers
// (`longhand-read papers`), the filed documents, which folds are open,
// `iso(section)`, a section's day as YYYY-MM-DD (the daily notes' own
// format is the page's to read), `today` as YYYY-MM-DD and the project's
// `name`. Each row has a `key` that stays the same when the list is read
// again, so the selection holds on its row, and `pick` when it can be
// selected.
.pragma library
.import "Say.js" as Say

// A paper as it is cited: "Moser et al. 2026", from the project's
// bibliography; its file's name when it has no entry.
function citeLabel(p) {
  var c = (p && p.cite) || {}
  return c.authors ? c.authors + (c.year ? " " + c.year : "") : (p ? p.title : "")
}

// Where a paper added with Alt+N is now: read, on the Shelf, or still to get.
function addedWhere(p) {
  if (p.pdf) return p.days && Object.keys(p.days).length > 0 ? "being read" : "on the Shelf"
  return p.zotero.group === "get" ? "to get" : "in References"
}

// "today", "yesterday", "3 days ago": when, by the day (`today` YYYY-MM-DD).
function addedWhen(at, today) {
  var d = new Date(at * 1000)
  var day = d.getFullYear() + "-" + ("0" + (d.getMonth() + 1)).slice(-2) + "-" + ("0" + d.getDate()).slice(-2)
  if (!today || day >= today) return "today"
  var n = Math.round((Date.parse(today + "T12:00:00") - Date.parse(day + "T12:00:00")) / 86400000)
  return n <= 1 ? "yesterday" : n + " days ago"
}

function citeTitle(p) {
  return (p && p.cite && p.cite.title) || ""
}

// "11 highlights, 6 questions" — what a day of reading left.
function marksSaid(h, q) {
  var bits = []
  if (h) bits.push(h + (h === 1 ? " highlight" : " highlights"))
  if (q) bits.push(q + (q === 1 ? " question" : " questions"))
  return bits.join(", ")
}

function sectionKey(s) {
  return "s:" + s.date + ":" + (s.heading || s.title || s.line)
}

// The open loops: each open box, then each waiting question. A section's
// own boxes are its `tasks` (the runner's, 2026-11-28); a day's boxes
// written outside any of its sections, its `boxes`. Each row keeps its box,
// so Enter lands on that line and not on the section's first.
function openRows(sections, papers) {
  var out = []
  for (var i = 0; i < sections.length; i++) {
    var s = sections[i], boxes = s.boxes || s.tasks || []
    for (var j = 0; j < boxes.length; j++) {
      if ((boxes[j].state || " ") !== " ") continue
      out.push({ kind: "box", pick: true, key: "b:" + s.date + ":" + boxes[j].line, section: s, index: i, box: boxes[j],
                 text: Say.plainLine("- [ ] " + boxes[j].text).replace(/^○\s*/, "") })
    }
  }
  for (var k = 0; k < papers.length; k++) {
    var p = papers[k]
    var qs = p.questions || []
    for (var m = 0; m < qs.length; m++)
      out.push({ kind: "question", pick: true, key: "q:" + p.pdf + ":" + qs[m].id, paper: p,
                 id: qs[m].id, text: qs[m].text, note: qs[m].note || "", page: qs[m].page, label: citeLabel(p) })
  }
  return out
}

var OPEN_SHOWN = 5
var MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

function _date(iso) {
  var m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(iso || ""))
  return m ? new Date(+m[1], +m[2] - 1, +m[3]) : null
}
function _iso(d) {
  return d.getFullYear() + "-" + ("0" + (d.getMonth() + 1)).slice(-2) + "-" + ("0" + d.getDate()).slice(-2)
}

// The week `today` is in, Monday to Sunday, as the week's page counts it
// (`longhand-agent week`): { from, to } as YYYY-MM-DD and its name,
// "16–22 Nov" (or "30 Nov – 6 Dec" across a month).
function weekOf(today) {
  var d = _date(today) || new Date()
  var mon = new Date(d.getFullYear(), d.getMonth(), d.getDate() - (d.getDay() + 6) % 7)
  var sun = new Date(mon.getFullYear(), mon.getMonth(), mon.getDate() + 6)
  var said = mon.getMonth() === sun.getMonth()
    ? mon.getDate() + "–" + sun.getDate() + " " + MONTHS[sun.getMonth()]
    : mon.getDate() + " " + MONTHS[mon.getMonth()] + " – " + sun.getDate() + " " + MONTHS[sun.getMonth()]
  return { from: _iso(mon), to: _iso(sun), said: said }
}

// What the week's page holds, counted: "3 papers read · 3 done · 3
// questions to bring" (the questions are every one still waiting, as on
// that page).
function weekSaid(weekDays, asked) {
  var papers = {}, read = 0, done = 0
  for (var i = 0; i < weekDays.length; i++) {
    var r = weekDays[i]
    if (r.kind === "read" && !papers[r.paper.pdf]) { papers[r.paper.pdf] = true; read++ }
    if (r.kind === "section") done += r.section.done || 0
  }
  var bits = []
  if (read) bits.push(read + (read === 1 ? " paper read" : " papers read"))
  if (done) bits.push(done + " done")
  if (asked) bits.push(asked + (asked === 1 ? " question to bring" : " questions to bring"))
  return bits.length > 0 ? bits.join(" · ") : "nothing written or read yet"
}

// The meetings in the days folded away, by name: "Bernd Meeting, Kick-off"
// (two at most, then "…").
function namedIn(days, name) {
  var names = []
  for (var i = 0; i < days.length; i++) {
    if (days[i].kind !== "section") continue
    var t = Say.sectionTitle(days[i].section, name).replace(/^#+\s*/, "").replace(/(^|\s)#[\w\/-]+/g, "").replace(/\s+/g, " ").trim()
    if (t !== "" && names.indexOf(t) < 0) names.push(t)
  }
  return names.length > 2 ? names.slice(0, 2).join(", ") + ", …" : names.join(", ")
}

// How a group of Zotero papers breaks down, in the words given for each
// state, most first: "62 DOI, 12 web page, 5 nothing".
function refsSaid(list, words) {
  var n = {}
  for (var i = 0; i < list.length; i++) n[list[i].zotero.state] = (n[list[i].zotero.state] || 0) + 1
  return Object.keys(words).filter(function (k) { return n[k] }).sort(function (a, b) { return n[b] - n[a] })
    .map(function (k) { return n[k] + " " + words[k] }).join(", ")
}

// What to tidy in Zotero among the project's papers (2026-12-08, Next 2),
// most first: "9 twice, 3 no year". A paper is counted once per thing.
function tidySaid(list) {
  var n = {}, word = function (t) { return /^in Zotero/.test(t) ? "twice" : t }
  for (var i = 0; i < list.length; i++) {
    var t = list[i].zotero.tidy || []
    for (var j = 0; j < t.length; j++) n[word(t[j])] = (n[word(t[j])] || 0) + 1
  }
  return Object.keys(n).sort(function (a, b) { return n[b] - n[a] || (a < b ? -1 : 1) })
    .map(function (k) { return n[k] + " " + k }).join(", ")
}

// The project's papers in three: a PDF here (to read), a PDF to get, and
// references with no file (Zotero's; 2026-12-06). For the summary and its bar.
function paperCounts(papers) {
  var c = { all: 0, here: 0, get: 0, refs: 0 }
  for (var i = 0; i < (papers || []).length; i++) {
    var p = papers[i]
    if (p.missing || p.kind === "document") continue
    c.all++
    if (p.pdf) c.here++
    else if (p.zotero && p.zotero.group === "get") c.get++
    else c.refs++
  }
  return c
}

function rows(sections, papers, docs, opts) {
  sections = sections || []
  papers = papers || []
  docs = docs || []
  opts = opts || {}
  var iso = opts.iso || function (s) { return s.date }
  var reading = [], shelf = [], files = [], away = []
  for (var i = 0; i < papers.length; i++) {
    var p = papers[i]
    if (p.missing) continue
    // A paper of the project's Zotero collection with no PDF here
    // (2026-12-06): listed apart, opened where it can be read.
    if (!p.pdf && p.zotero) { away.push(p); continue }
    if (p.kind === "document") files.push({ kind: "doc", pick: true, key: "d:" + p.pdf, pdf: p.pdf, name: p.title })
    else if (p.days && Object.keys(p.days).length > 0) reading.push(p)
    else shelf.push(p)
  }
  // A filed document that is also in the project's folder is one file,
  // listed once (2026-12-03: two papers filed into projects/respro/docs
  // showed as four). The folder's rows name it by its path in the vault,
  // the filed ones by the whole path on the disk.
  var inFolder = files.map(function (f) { return "/" + String(f.pdf).replace(/\\/g, "/").replace(/^\/+/, "") })
  for (var d = 0; d < docs.length; d++) {
    var whole = String(docs[d].path || "").replace(/\\/g, "/")
    if (inFolder.some(function (end) { return whole.length >= end.length && whole.substring(whole.length - end.length) === end })) continue
    files.push({ kind: "doc", pick: true, key: "f:" + docs[d].path, doc: docs[d], name: docs[d].name })
  }
  // Nothing under the tag yet: its two pages still (a new project's page
  // has its sessions and deadlines), and the view says how to start one
  // under them (2026-11-28; it hid both pages until then).

  // The whole project in one scroll, first: its page (its key, `act`).
  var out = [{ kind: "page", pick: true, key: "page:project", page: "project", text: "Project page", act: "listPage",
               role: "The whole project in one scroll: what's next, deadlines, papers, files, every section" }]
  var open = openRows(sections, reading)
  if (open.length > 0) {
    out.push({ kind: "cap", key: "cap:open", text: "OPEN · " + open.length })
    // A long band would push the days off the sidebar: the first OPEN_SHOWN,
    // the rest one line away.
    if (open.length > OPEN_SHOWN + 1 && !opts.open) {
      out = out.concat(open.slice(0, OPEN_SHOWN))
      out.push({ kind: "fold", pick: true, key: "fold:open", fold: "open", open: false,
                 text: (open.length - OPEN_SHOWN) + " more open" })
    } else {
      out = out.concat(open)
      if (open.length > OPEN_SHOWN + 1)
        out.push({ kind: "fold", pick: true, key: "fold:open", fold: "open", open: true, text: "fewer" })
    }
  }

  // The days: a section, or a paper read that day. Sections before reading
  // on the same day; newest day first. Papers read the same day: the one
  // read last first, by when its note was saved (a mark keeps only its day,
  // 2026-11-22). That time is a paper's last day only; an earlier day of it
  // goes after those known, in the papers' order.
  // A day that holds only open boxes is all in OPEN already: not twice.
  // The same heading twice in a day: a key each, by its place among them.
  var days = [], seen = {}
  for (var a = 0; a < sections.length; a++) {
    var sb = sections[a].boxes || []
    if (!sections[a].heading && sb.length > 0 && sb.every(function (x) { return (x.state || " ") === " " })) continue
    var sk = sectionKey(sections[a])
    seen[sk] = (seen[sk] || 0) + 1
    if (seen[sk] > 1) sk += "#" + seen[sk]
    days.push({ kind: "section", pick: true, key: sk, section: sections[a], index: a,
                day: iso(sections[a]), order: 0, seq: a })
  }
  for (var b = 0; b < reading.length; b++) {
    var pd = reading[b].days
    for (var day in pd)
      days.push({ kind: "read", pick: true, key: "r:" + reading[b].pdf + ":" + day, paper: reading[b], day: day,
                  label: citeLabel(reading[b]), said: marksSaid(pd[day].h, pd[day].q), order: 1, seq: b,
                  saved: day === reading[b].last ? (reading[b].saved || 0) : 0 })
  }
  days.sort(function (x, y) {
    return x.day !== y.day ? (x.day < y.day ? 1 : -1) : x.order !== y.order ? x.order - y.order
      : (x.saved || 0) !== (y.saved || 0) ? (y.saved || 0) - (x.saved || 0) : x.seq - y.seq
  })

  // Upcoming days (future daily notes), then this week under its page, then earlier folded.
  var week = weekOf(opts.today)
  var upcoming = days.filter(function (x) { return x.day > week.to })
  var thisWeek = days.filter(function (x) { return x.day >= week.from && x.day <= week.to })
  var earlier = days.filter(function (x) { return x.day < week.from })
  var asked = open.filter(function (x) { return x.kind === "question" }).length
  if (upcoming.length > 0) {
    out.push({ kind: "cap", key: "cap:upcoming", text: "UPCOMING" })
    out = out.concat(upcoming)
  }
  out.push({ kind: "cap", key: "cap:week", text: "THIS WEEK · " + week.said.toUpperCase() })
  out.push({ kind: "page", pick: true, key: "page:week", page: "week", text: "Week page", act: "listWeek",
             role: "For a supervisor update or the diary: done, written, read, still open, questions to bring",
             said: weekSaid(thisWeek, asked) })
  out = out.concat(thisWeek)
  if (earlier.length > 0) {
    var count = {}
    for (var e = 0; e < earlier.length; e++) count[earlier[e].day] = true
    var n = Object.keys(count).length, named = namedIn(earlier, opts.name)
    out.push({ kind: "fold", pick: true, key: "fold:earlier", fold: "earlier", open: !!opts.earlier,
               text: "Earlier · " + n + (n === 1 ? " day" : " days") + (named !== "" && !opts.earlier ? " · " + named : "") })
    if (opts.earlier) out = out.concat(earlier)
  }

  // Added with Alt+N this past week (2026-12-09, Pedro: "i don't see how
  // the interface helps me visualize any of that"): the newest first,
  // each saying how it came (new in Zotero, or filed from it) and where it
  // is now. Each is in its usual place below too. Open until folded.
  // Where Alt+N is offered: in a project whose papers come from Zotero,
  // its collection empty yet included (`opts.zotero`, longhand-read's hasZotero).
  if (opts.zotero || papers.some(function (p) { return !p.missing && p.zotero && p.zotero.source !== "bib" }))
    out.push({ kind: "page", pick: true, key: "page:add", page: "add", text: "Add a paper", act: "listAddPaper",
               role: "Paste its DOI or the article's link: it goes into Zotero, in this project, and its PDF is got" })
  var fresh = papers.filter(function (p) { return !p.missing && p.zotero && p.zotero.added })
  if (fresh.length > 0) {
    fresh.sort(function (x, y) { return y.zotero.added.at - x.zotero.added.at })
    var shown = opts.added !== false
    out.push({ kind: "fold", pick: true, key: "fold:added", fold: "added", open: shown,
               text: "Just added · " + fresh.length })
    if (shown)
      for (var na = 0; na < fresh.length; na++) {
        var np = fresh[na], nz = np.zotero
        out.push({ kind: "paper", pick: true, key: "n:" + (nz.item || np.pdf), paper: np, away: !np.pdf, added: true,
                   label: citeLabel(np),
                   title: [addedWhere(np), (nz.added.how === "filed" ? "was in your Zotero, filed here" : "new in Zotero"),
                           addedWhen(nz.added.at, opts.today)].join(" · ") })
      }
  }
  if (shelf.length > 0) {
    shelf.sort(function (x, y) { return citeLabel(x).toLowerCase() < citeLabel(y).toLowerCase() ? -1 : 1 })
    out.push({ kind: "fold", pick: true, key: "fold:shelf", fold: "shelf", open: !!opts.shelf,
               text: "Shelf · " + shelf.length + " not begun" })
    if (opts.shelf)
      for (var c = 0; c < shelf.length; c++)
        out.push({ kind: "paper", pick: true, key: "p:" + shelf[c].pdf, paper: shelf[c],
                   label: citeLabel(shelf[c]), title: citeTitle(shelf[c]) })
  }
  // A Zotero collection's papers with no PDF here (2026-12-06, Pedro's
  // pick A + C): grouped by what can be done next. To get: a PDF Zotero
  // has on another computer or lost, whose file can still be fetched.
  // References: no file at all (a DOI, a saved web page, a link), to be
  // cited or found. One entry Zotero has twice is one paper, said once.
  // A paper of a .bib in the project's folder (2026-12-08): "bib" to get.
  var order = { elsewhere: 0, lost: 1, bib: 1.5, page: 2, link: 3, doi: 4, none: 5 }
  var byState = function (x, y) {
    var a = order[x.zotero.state] || 0, b = order[y.zotero.state] || 0
    if (a !== b) return a - b
    return citeLabel(x).toLowerCase() < citeLabel(y).toLowerCase() ? -1 : 1
  }
  var get = away.filter(function (p) { return p.zotero.group === "get" }).sort(byState)
  var refs = away.filter(function (p) { return p.zotero.group !== "get" }).sort(byState)
  var awayRows = function (list) {
    return list.map(function (p) {
      var t = citeTitle(p), l = citeLabel(p)
      return { kind: "paper", pick: true, key: "z:" + p.zotero.item, paper: p, away: true,
               label: l + (p.zotero.copies > 1 ? " · " + p.zotero.copies + " in Zotero" : ""),
               title: p.zotero.say + (t !== "" && t !== l ? " · " + t : "") }
    })
  }
  if (get.length > 0) {
    out.push({ kind: "fold", pick: true, key: "fold:get", fold: "get", open: !!opts.get,
               text: "To get · " + get.length + " · " + refsSaid(get, { elsewhere: "not downloaded", lost: "lost, address kept", bib: "from your .bib" }) })
    if (opts.get) out = out.concat(awayRows(get))
  }
  if (refs.length > 0) {
    out.push({ kind: "fold", pick: true, key: "fold:refs", fold: "refs", open: !!opts.refs,
               text: "References · " + refs.length + " · " + refsSaid(refs, { doi: "DOI", page: "web page", link: "link", none: "nothing" }) })
    if (opts.refs) out = out.concat(awayRows(refs))
  }
  // Papers whose record in Zotero lacks something or is there twice
  // (2026-12-08, Next 2): listed again here as a list to work through in
  // Zotero, never fixed by Longhand. Each says what it lacks.
  var tidy = papers.filter(function (p) { return !p.missing && p.zotero && (p.zotero.tidy || []).length > 0 })
  if (tidy.length > 0) {
    tidy.sort(function (x, y) { return citeLabel(x).toLowerCase() < citeLabel(y).toLowerCase() ? -1 : 1 })
    out.push({ kind: "fold", pick: true, key: "fold:tidy", fold: "tidy", open: !!opts.tidy,
               text: "To tidy in Zotero · " + tidy.length + " · " + tidySaid(tidy) })
    if (opts.tidy)
      for (var u = 0; u < tidy.length; u++) {
        var tp = tidy[u], tl = citeLabel(tp), tt = citeTitle(tp)
        out.push({ kind: "paper", pick: true, key: "t:" + (tp.zotero.item || tp.pdf), paper: tp, away: !tp.pdf, tidy: true,
                   label: tl, title: tp.zotero.tidy.join(", ") + (tt !== "" && tt !== tl ? " · " + tt : "") })
      }
  }
  if (files.length > 0) {
    out.push({ kind: "fold", pick: true, key: "fold:files", fold: "files", open: !!opts.files,
               text: "Files · " + files.length })
    if (opts.files) out = out.concat(files)
  }
  return out
}

// The key of the row `d` steps from `key` among those that can be picked
// (the first when `key` is not in the list — the first that is not a page,
// so a project opens on what is open in it, its page one key up).
function step(list, key, d) {
  var picks = []
  for (var i = 0; i < list.length; i++) if (list[i].pick) picks.push(list[i].key)
  if (picks.length === 0) return ""
  var at = picks.indexOf(key)
  if (at < 0) { var f = find(list, ""); return f ? f.key : picks[0] }
  return picks[Math.max(0, Math.min(picks.length - 1, at + d))]
}

// The row with this key, else the first that can be picked and is not a
// page (a page when there is nothing else); null for none.
function find(list, key) {
  var first = null, page = null
  for (var i = 0; i < list.length; i++) {
    if (list[i].key === key) return list[i]
    if (!list[i].pick) continue
    if (list[i].kind === "page") { if (!page) page = list[i] }
    else if (!first) first = list[i]
  }
  return first || page
}
