// Rows — the note as the page draws it: one row per line, with the markdown
// that only says *what kind* of line it is lifted off and drawn instead.
//
// `# `, `- `, `- [ ] `, `1. `, `> `, `> [!private] ` and leading indentation
// are the row's prefix; what is left is the row's body, the only part the
// student types into. Joining prefix and body gives back the line exactly,
// so the note on disk is never rewritten — it changes only where the student
// typed. Lines inside frontmatter or a code fence keep their markdown: there
// it is the content.
//
// A blank line is drawn as what it is: one empty line, a line's height,
// wherever it stands (2026-12-05). The cursor stops on it as on any line.
//
// A checkbox line can also carry a tail: `📅 2026-10-16 17:00 ^d6`, the
// date of the deadline it stands for and an Obsidian block id naming that
// deadline (#6). The tail is lifted too and drawn as a date at the line's
// end; the body is only the words before it.
//
// An unbound checkbox whose words end in a date ("… by 30 oct") carries it
// as read (Dates.js): where in the body the date words start (`cueAt`, -1
// when none) and how the date reads (`cueLabel`) — what the page lights up
// while the line is being written, and binds when it is left.
.pragma library
.import "Blocks.js" as Blocks
.import "Bound.js" as Bound
.import "Dates.js" as Dates
.import "Links.js" as Links
.import "Say.js" as Say

var HEADING_RE = /^(#{1,6} )(.*)$/
var CALLOUT_RE = /^(>[ \t]?\[!([^\]]+)\][+-]?[ \t]?)(.*)$/
var QUOTE_RE = /^((?:>[ \t]?)+)(.*)$/
var TASK_RE = /^([-*+] \[([ xX\-])\] )(.*)$/
var BULLET_RE = /^([-*+] )(.*)$/
var ORDERED_RE = /^((\d+)([.)]) )(.*)$/
var FENCE_RE = /^[ \t]*(?:>[ \t]?)*[ \t]*(```|~~~)/
// The tail of a checkbox the page draws instead of showing, in the Tasks
// plugin's order: a priority, the day it was made (➕), its start (🛫), the
// day to work on it (⏳), a due date (and time), the day it was closed (❌
// cancelled, ✅ done), then the anchor. The priority and the do-date are
// drawn in the pill beside the due date (2026-11-17: a do-date accepted from
// the planner read "⏫ ⏳ 2026-10-26" in the middle of the person's words).
var TAIL_RE = /^([\s\S]*?)((?:\s+(⏫|🔼|🔺|🔽|⏬))?(?:\s+➕\s*\d{4}-\d{2}-\d{2})?(?:\s+🛫\s*\d{4}-\d{2}-\d{2})?(?:\s+⏳\s*(\d{4}-\d{2}-\d{2}))?(?:\s+📅\s*(\d{4}-\d{2}-\d{2})(?:\s+(\d{1,2}:\d{2}))?)?(?:\s+[❌✅]\s*(\d{4}-\d{2}-\d{2}))?(?:\s+\^t[a-z0-9]{6})?(?:\s+\^d(\d+))?\s*)$/
var MARKS_RE = /^(?:\s+(?:⏫|🔼|🔺|🔽|⏬))?(?:\s+➕\s*\d{4}-\d{2}-\d{2})?(?:\s+🛫\s*\d{4}-\d{2}-\d{2})?(?:\s+⏳\s*\d{4}-\d{2}-\d{2})?/
var DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
var MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

// Indentation as nesting depth: a tab is a level, and so is every started
// run of four spaces (two-space and four-space lists both nest by one).
function levelOf(indent) {
  var tabs = 0, spaces = 0
  for (var i = 0; i < indent.length; i++) {
    if (indent.charAt(i) === "\t") tabs++
    else spaces++
  }
  return Math.min(8, tabs + Math.ceil(spaces / 4))
}

function make(kind, indent, marker, body) {
  return {
    kind: kind, indent: indent, marker: marker, body: body,
    prefixLen: indent.length + marker.length, level: levelOf(indent),
    checked: false, cancelled: false, ordinal: "", headingLevel: 0, callout: "",
    suffix: "", marks: "", dateTail: "", deadline: 0, tid: "", dueLabel: "", dueAt: 0, doDay: "", cueAt: -1, cueEnd: -1, cueLabel: "", cueBad: false,
    tableRow: -1, tableStart: -1, tableLen: 0,
    quoteLead: "", quoteDepth: 0, outerLevel: 0
  }
}

// How many quote layers a run of `>` markers is.
function depthOf(quote) { return (quote.match(/>/g) || []).length }

// One line, outside frontmatter and fences.
//
// A quote's or a callout's lines are read in layers (2026-10-27, the
// student's ask: bullets and checkboxes in a private block): the
// indentation, then the `>` markers, and what is left is read again as a
// line of its own. `> - [ ] call mum` is a task, its `> ` the row's `quoteLead`
// and part of its `indent`, so Enter carries `> - [ ] ` and Backspace takes
// the box first and the quote after. A line inside a quote that is only
// words stays a "quote" row, as before; so does a callout's first line.
function parseLine(raw) {
  var m = raw.match(/^([ \t]*)([\s\S]*)$/)
  var indent = m[1], rest = m[2]
  var x
  if (indent === "") {
    if ((x = rest.match(HEADING_RE))) {
      var h = make("heading", "", x[1], x[2])
      h.headingLevel = x[1].length - 1
      return h
    }
  }
  if ((x = rest.match(CALLOUT_RE))) {
    var c = make("calloutHead", indent, x[1], x[3])
    c.callout = x[2].trim().toLowerCase()
    c.quoteDepth = 1
    c.outerLevel = c.level
    return c
  }
  if ((x = rest.match(QUOTE_RE))) {
    var quote = x[1], inner = parseLine(x[2])
    var depth = depthOf(quote)
    if (inner.kind === "plain" || inner.kind === "blank" || inner.kind === "quote") {
      // Words in a quote (or a quote in a quote, its markers one run).
      var q = make("quote", indent, quote + (inner.kind === "quote" ? inner.marker : ""), inner.kind === "quote" ? inner.body : x[2])
      q.quoteDepth = depth + (inner.kind === "quote" ? inner.quoteDepth : 0)
      q.outerLevel = q.level
      return q
    }
    var lead = indent + quote
    inner.quoteLead = lead
    inner.indent = lead + inner.indent
    inner.prefixLen += lead.length
    inner.quoteDepth = depth
    inner.outerLevel = levelOf(indent)
    inner.level = inner.outerLevel + inner.level
    return inner
  }
  if ((x = rest.match(TASK_RE))) {
    var t = make("task", indent, x[1], x[3])
    // A cancelled box (`[-]`, a drop) is closed too: drawn with a dash, and
    // its tag and dates lifted like any other's (docs/tasks.md: no tag is
    // ever seen inside Longhand).
    t.checked = x[2] !== " "
    t.cancelled = x[2] === "-"
    liftTail(t)
    // A box with a 📅 at its end has its date: words before it light up
    // nothing (a line Tab bound while its number is on its way, too).
    if (t.deadline <= 0 && t.dueAt <= 0) readCue(t)
    return t
  }
  if ((x = rest.match(BULLET_RE))) return make("bullet", indent, x[1], x[2])
  if ((x = rest.match(ORDERED_RE))) {
    var o = make("ordered", indent, x[1], x[4])
    o.ordinal = x[2] + x[3]
    return o
  }
  // A line that is only an image (docs/files.md, 2026-10-27): the picture
  // is drawn, and its source is the row's body, shown while the cursor is
  // on it.
  if (rest !== "" && Links.imageLine(rest)) return make("image", indent, "", rest)
  return make(rest === "" ? "blank" : "plain", indent, "", rest)
}

// Take a bound checkbox's tail off its body. Only a real tail is lifted: a
// body that merely ends in spaces keeps them (they are being typed).
function liftTail(t) {
  var m = t.body.match(TAIL_RE)
  if (!m || !(m[3] || m[4] || m[5] || m[7] || m[8] || /\^t[a-z0-9]{6}\s*$/.test(m[2]))) return
  t.body = m[1]
  t.suffix = m[2]
  // The tail owns one space before it; more are the words' own — a space
  // just typed at their end, which the tail would otherwise swallow.
  var lead = t.suffix.match(/^\s*/)[0]
  if (lead.length > 1) {
    t.body += lead.substring(0, lead.length - 1)
    t.suffix = t.suffix.substring(lead.length - 1)
  }
  // The tail in two: the marks a date never replaces (priority, made,
  // start, the day to work on it) and the date part every binding,
  // reschedule and catch-up writes afresh. A writer keeps `marks`.
  t.marks = t.suffix.match(MARKS_RE)[0]
  t.dateTail = t.suffix.substring(t.marks.length)
  t.deadline = m[8] ? parseInt(m[8], 10) : 0
  // A task's id (docs/tasks.md), in the tail before a deadline's tag.
  var tm = t.suffix.match(/\s\^t([a-z0-9]{6})(?:\s+\^d\d+)?\s*$/)
  t.tid = tm ? tm[1] : ""
  if (m[5]) {
    var d = m[5].split("-")
    var hm = m[6] ? m[6].split(":") : ["23", "59"]
    var at = new Date(+d[0], +d[1] - 1, +d[2], +hm[0], +hm[1])
    t.dueAt = at.getTime()
    // An open one says what the dashboard says of it ("due today", "3 days
    // late", "due Fri 4 Dec"), so the two never read differently; a closed
    // one, when it was due. Read again at midnight (NoteEditor's clock).
    t.dueLabel = t.checked ? dayLabel(at, !!m[6]) : dueSay(at)
  }
  // The day to work on it (⏳), shown whenever it differs from the due day
  // (including past days, matching the dashboard's "do yesterday").
  if (m[4] && !t.checked) {
    t.doDay = m[4]
    var w = m[4].split("-")
    var on = new Date(+w[0], +w[1] - 1, +w[2], 23, 59)
    var due = t.dueAt ? new Date(t.dueAt) : null
    var sameDay = due && due.getFullYear() === on.getFullYear() && due.getMonth() === on.getMonth() && due.getDate() === on.getDate()
    if (!sameDay)
      t.dueLabel = "do " + doLabel(on) + (t.dueLabel ? " · " + t.dueLabel : "")
  }
  if (m[3]) t.dueLabel = (/⏫|🔼|🔺/.test(m[3]) ? "▲" : "▽") + (t.dueLabel ? " " + t.dueLabel : "")
}

function startOfToday() {
  var n = new Date()
  return new Date(n.getFullYear(), n.getMonth(), n.getDate()).getTime()
}

// "yesterday", "today", "tomorrow", a weekday within the week, else the day.
function doLabel(at) {
  var days = Math.round((new Date(at.getFullYear(), at.getMonth(), at.getDate()).getTime() - startOfToday()) / 86400000)
  if (days === -1) return "yesterday"
  if (days === 0) return "today"
  if (days === 1) return "tomorrow"
  return days > 1 && days < 7 ? DAYS[at.getDay()] : dayLabel(at, false)
}

// "Fri 30 Oct", "Mon 8 Feb 2027", "Fri 16 Oct · 17:00".
function dayLabel(at, timed) {
  return DAYS[at.getDay()] + " " + at.getDate() + " " + MONTHS[at.getMonth()]
    + (at.getFullYear() !== new Date().getFullYear() ? " " + at.getFullYear() : "")
    + (timed ? " · " + (at.getHours() < 10 ? "0" : "") + at.getHours() + ":" + (at.getMinutes() < 10 ? "0" : "") + at.getMinutes() : "")
}

// An open deadline's day, as the dashboard says it (Say.sayDue).
function dueSay(at) {
  var iso = at.getFullYear() + "-" + (at.getMonth() < 9 ? "0" : "") + (at.getMonth() + 1) + "-"
    + (at.getDate() < 10 ? "0" : "") + at.getDate() + " "
    + (at.getHours() < 10 ? "0" : "") + at.getHours() + ":" + (at.getMinutes() < 10 ? "0" : "") + at.getMinutes()
  return Say.sayDue(iso, new Date())
}

// A date at the end of an unbound checkbox's words, as read.
function readCue(t) {
  var c = Bound.cue(t.body)
  var w = c ? Dates.read(c.phrase) : null
  // A date meant but not read ("by 5pm on the 3rd"): lit, and said so,
  // never bound (cueBad).
  if (!w && !(c && Bound.meantAsDate(c.phrase))) return
  var from = c.cueFrom !== undefined ? c.cueFrom : c.head.length
  var end = c.cueEnd !== undefined ? c.cueEnd : t.body.length
  var rest = t.body.substring(from, end)
  t.cueAt = from + (rest.length - rest.replace(/^\s+/, "").length)
  t.cueEnd = end
  // The pill it will become, as it will read.
  t.cueBad = !w
  t.cueLabel = w ? dueSay(new Date(w.ms)) : "not a date yet"
}

// The whole note as rows. Each row also carries:
//   raw        the line as it is on disk
//   start      offset of the line in the text
//   blank      a whitespace-only line outside fences: drawn as one empty line
//   lead       a blank line before any text
//   priv       inside a `> [!private]` callout
//   paperEnd   the last line of one
//   paperAbove, paperBelow   a blank line touching one, above it or below
//   space      the air above the row, in body ems (spaceAbove)
//   bodyEnd    offset where the words end (before a bound line's tail)
// `prev`, the rows of the text before an edit, lets an edit inside one line
// that changes nothing around it be read as that line alone (`edited`).
function derive(text, prev) {
  var lines = text.split("\n")
  var quick = prev ? edited(lines, prev) : null
  if (quick) return quick
  // Only frontmatter and private callouts are read off the blocks: a note
  // with neither has nothing to find there (Blocks.split hashes every block).
  var blocks = lines[0] === "---" || /\[!private\]/i.test(text) ? Blocks.split(text) : []
  var front = [], priv = []
  for (var b = 0; b < blocks.length; b++) {
    for (var l = blocks[b].start; l < blocks[b].end; l++) {
      if (blocks[b].kind === "frontmatter") front[l] = true
      if (blocks[b].private && blocks[b].kind === "callout") priv[l] = true
    }
  }

  var out = []
  var pos = 0
  var fence = false
  var seenText = false
  var lastText = null   // the last row with text
  var blanks = 0        // blank lines since it
  for (var i = 0; i < lines.length; i++) {
    var raw = lines[i]
    var r
    if (front[i]) {
      r = make("front", "", "", raw)
    } else if (fence || FENCE_RE.test(raw)) {
      // A fence inside a quote keeps its `>` as the row's lead, so the code
      // is drawn without it and Enter carries it.
      var qm = raw.match(/^([ \t]*)((?:>[ \t]?)+)([\s\S]*)$/)
      if (qm) {
        r = make("code", qm[1] + qm[2], "", qm[3])
        r.quoteLead = qm[1] + qm[2]
        r.quoteDepth = depthOf(qm[2])
        r.level = r.outerLevel = levelOf(qm[1])
      } else {
        r = make("code", "", "", raw)
      }
      if (FENCE_RE.test(raw)) fence = !fence
    } else {
      r = parseLine(raw)
    }
    r.raw = raw
    r.start = pos
    r.bodyEnd = pos + r.prefixLen + r.body.length
    r.priv = !!priv[i]
    r.blank = r.kind === "blank"
    r.lead = r.blank && !seenText
    if (r.blank) {
      // Every blank line is one whole empty line, the first as much as the
      // fifth, the cursor on it or not (2026-12-05), so each Enter moves
      // down a line, each Backspace up one, and the empty lines can be
      // counted by eye. The first used to be a paragraph's space that
      // opened to a line under the cursor (2026-11-13: the rest became
      // lines), and blank lines were taken off a heading's air, so a
      // keystroke could move the cursor a third of a line, or nothing.
      // It takes what a line of a paragraph takes, its air above included,
      // so the first letter typed on it moves nothing below.
      r.space = SPACE.line
      blanks++
    } else {
      r.space = lastText ? spaceAbove(lastText, r, blanks) : 0
      lastText = r
      blanks = 0
      seenText = true
    }
    out.push(r)
    pos += raw.length + 1
  }
  // The sunk paper's edges (2026-11-13): the last line of a private block,
  // which carries the paper's bottom margin, and a blank line touching the
  // paper above or below it, which keeps clear of it when opened.
  for (var e = 0; e < out.length; e++) {
    var below = e + 1 < out.length && out[e + 1].priv
    out[e].paperEnd = out[e].priv && !below
    out[e].paperAbove = out[e].blank && e > 0 && out[e - 1].priv
    out[e].paperBelow = out[e].blank && below
  }
  markTables(out)
  return out
}

// How a line reads to Blocks.split, which decides what is frontmatter and
// what a private callout: two lines alike here leave the blocks as they were.
function blockShape(line) {
  return [Blocks.isBlank(line), Blocks.HEADING_RE.test(line), Blocks.QUOTE_RE.test(line), Blocks.PRIVATE_RE.test(line),
          Blocks.LIST_RE.test(line), Blocks.INDENT_RE.test(line)].join()
}

// The rows after an edit inside one line (typing, mostly), read as that
// line alone, or null when the edit may change anything around it: when it
// touches frontmatter, a fence, a table or a block's edge, or a line turns
// blank or written. The line's own row is read again, the next line with
// words gets its air above anew, the lines after it move along (their
// rows' offsets changed where they are: `prev` is not to be read for the
// text before the edit afterwards); every other row is the one it was. What `derive` would give, without reading
// the note again on every keystroke (2026-12-09: a 1000-line note took
// 19 ms a letter).
function edited(lines, prev) {
  if (lines.length !== prev.length) return null
  var c = -1
  for (var i = 0; i < lines.length; i++) {
    if (lines[i] === prev[i].raw) continue
    if (c >= 0) return null
    c = i
  }
  if (c < 0) return null      // nothing changed: read again (the clock's new day)
  var old = prev[c], raw = lines[c]
  if (old.kind === "front" || old.kind === "code" || old.kind === "table") return null
  if (raw === "---" || old.raw === "---" || FENCE_RE.test(raw)) return null
  if (TABLE_LINE.test(raw) || TABLE_SEP.test(raw) || TABLE_LINE.test(old.raw) || TABLE_SEP.test(old.raw)) return null
  if (blockShape(raw) !== blockShape(old.raw)) return null
  var r = parseLine(raw)
  if ((r.kind === "blank") !== old.blank) return null
  r.raw = raw
  r.start = old.start
  r.bodyEnd = r.start + r.prefixLen + r.body.length
  r.priv = old.priv
  r.blank = old.blank
  r.lead = old.lead
  r.paperEnd = old.paperEnd
  r.paperAbove = old.paperAbove
  r.paperBelow = old.paperBelow
  // The rows with words either side: a table's was read as a line of words
  // when its air was given (markTables comes after), so beside one, read all.
  var p = c - 1
  while (p >= 0 && prev[p].blank) p--
  var d = -1
  if (!r.blank) {
    d = c + 1
    while (d < prev.length && prev[d].blank) d++
    if (d >= prev.length) d = -1
  }
  if ((p >= 0 && prev[p].kind === "table") || (d >= 0 && prev[d].kind === "table")) return null
  r.space = r.blank ? SPACE.line : p >= 0 ? spaceAbove(prev[p], r, c - 1 - p) : 0
  var delta = raw.length - old.raw.length
  var out = prev.slice()
  out[c] = r
  // The lines after it only move along: their offsets are moved where they
  // are (2026-12-09: copying each of them was most of a keystroke's time
  // in a long note). Only the next line with words is a new row, its air
  // above being read anew, so the model sees what changed in it.
  if (delta !== 0) {
    for (var j = c + 1; j < prev.length; j++) {
      prev[j].start += delta
      prev[j].bodyEnd += delta
    }
  }
  if (d >= 0) {
    var x = Object.assign({}, prev[d])
    x.space = spaceAbove(r, x, d - c - 1)
    out[d] = x
  }
  // Which rows are new to the model (NoteEditor.syncRows): the rest only moved.
  out.changed = d >= 0 ? [c, d] : [c]
  return out
}

// A GFM table (docs/files.md, 2026-10-27): a line of cells, then the line
// of dashes that says how each column aligns, then more lines of cells.
// Its rows become one block, `tableRow` 0 the header, 1 the dashes, then
// the body; `tableStart` and `tableLen` say where the block is, so the
// whole table shows its source while the cursor is anywhere in it.
var TABLE_LINE = /^[ \t]*\|.*\|[ \t]*$/
var TABLE_SEP = /^[ \t]*\|?[ \t]*:?-+:?[ \t]*(\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$/

function markTables(rows) {
  for (var i = 0; i + 1 < rows.length; i++) {
    var r = rows[i]
    if (r.kind !== "plain" || !TABLE_LINE.test(r.raw) || !TABLE_SEP.test(rows[i + 1].raw)) continue
    var n = 2
    while (i + n < rows.length && (rows[i + n].kind === "plain" || rows[i + n].kind === "bullet") && TABLE_LINE.test(rows[i + n].raw)) n++
    for (var k = 0; k < n; k++) {
      var t = rows[i + k]
      t.kind = "table"
      t.tableRow = k
      t.tableStart = i
      t.tableLen = n
      if (k > 0) t.space = 0
    }
    i += n - 1
  }
}

// A table line's cells, trimmed; `\|` is a pipe inside a cell.
function cells(line) {
  var s = String(line).trim()
  if (s.charAt(0) === "|") s = s.substring(1)
  if (s.charAt(s.length - 1) === "|" && s.charAt(s.length - 2) !== "\\") s = s.substring(0, s.length - 1)
  var out = [], cur = ""
  for (var i = 0; i < s.length; i++) {
    var c = s.charAt(i)
    if (c === "\\" && s.charAt(i + 1) === "|") { cur += "|"; i++; continue }
    if (c === "|") { out.push(cur.trim()); cur = ""; continue }
    cur += c
  }
  out.push(cur.trim())
  return out
}

// Where each of those cells is in the line, as [a, b) without the spaces
// round it: what a click on a drawn cell lands in (2026-11-27). `from`
// and `to` are the whole cell between its pipes, spaces and all.
function cellSpans(line) {
  line = String(line)
  var a = 0, b = line.length
  while (a < b && /\s/.test(line.charAt(a))) a++
  while (b > a && /\s/.test(line.charAt(b - 1))) b--
  if (line.charAt(a) === "|") a++
  if (b > a && line.charAt(b - 1) === "|" && line.charAt(b - 2) !== "\\") b--
  var out = [], from = a
  var push = function (x, y) {
    var x0 = x, y0 = y
    while (x < y && /\s/.test(line.charAt(x))) x++
    while (y > x && /\s/.test(line.charAt(y - 1))) y--
    out.push({ a: x, b: y, from: x0, to: y0 })
  }
  for (var i = a; i < b; i++) {
    var c = line.charAt(i)
    if (c === "\\" && line.charAt(i + 1) === "|") { i++; continue }
    if (c === "|") { push(from, i); from = i + 1 }
  }
  push(from, b)
  return out
}

// How each column aligns, from the line of dashes: "left", "center", "right".
function aligns(sep) {
  return cells(sep).map(function (c) {
    var l = c.charAt(0) === ":", r = c.charAt(c.length - 1) === ":"
    return l && r ? "center" : r ? "right" : "left"
  })
}

// The page's vertical rhythm, in body ems. More above a heading than below
// it, so a heading sits with what it heads; list items close; the lines of
// one quote or callout with none between them, of a fence or frontmatter
// a little (their face has no leading of its own). Blank
// lines in the markdown add one empty line each on top of this, and take
// nothing off it (2026-12-05), so each one moves what follows by exactly a
// line. A title gets a clearing of its own (2.0
// since 2026-10-15): air above is the quietest way to say "this starts
// something", and it was doing none of that work before.
var SPACE = { line: 0.25, codeLine: 0.2, item: 0.25, change: 0.5, belowHeading: 0.35,
              heading: [0, 2.0, 1.4, 1.1, 0.9, 0.9, 0.9] }

function listy(r) { return r.kind === "task" || r.kind === "bullet" || r.kind === "ordered" }

// The space above row `r`, whose previous row with text is `p`, with
// `blank` blank lines between them: they part two quotes into two blocks,
// and otherwise change nothing here (each is drawn as a line of its own).
function spaceAbove(p, r, blank) {
  // Inside one quote or callout the lines keep together, as a block's do:
  // a heading there is a change, not a section of the note.
  if (r.quoteDepth > 0 && p.quoteDepth > 0 && blank === 0) {
    if (r.kind === "heading") return SPACE.change
    if (listy(r) && listy(p)) return SPACE.item
    if (r.kind === "quote" && p.kind !== "heading") return 0
    return p.kind === "calloutHead" ? 0 : SPACE.line
  }
  if (r.kind === "heading") return SPACE.heading[r.headingLevel]
  if (p.kind === "heading") return SPACE.belowHeading
  if (r.kind === "quote" && (p.kind === "quote" || p.kind === "calloutHead")) return 0
  // Code and frontmatter are plain text, with no leading of their own: a
  // little air between their lines keeps them from reading cramped beside
  // the prose's (2026-12-05: 1.2 against the prose's 1.6).
  if (r.kind === p.kind && (r.kind === "code" || r.kind === "front")) return SPACE.codeLine
  if (listy(r) && listy(p)) return SPACE.item
  if (r.kind === "plain" && p.kind === "plain") return SPACE.line
  return SPACE.change
}

// A list's markers after lines in it moved to another level (Tab,
// Shift+Tab). A moved item takes the kind of the item before it at its new
// level — a number counts on from that one's, a bullet stays a bullet — or,
// first at its level, keeps its kind, a number starting at 1. Numbers in
// the list then count on within each level, from where each run starts.
// Checkboxes are never turned into anything. Returns [{ line, marker }]
// for the lines whose marker should change.
//
// `kept`: the lines did not move, they are new or changed kind where they
// are (Enter, a marker typed over another) — every item keeps its kind and
// only the numbers count on.
function inList(r) { return listy(r) || (r.kind === "plain" && r.level > 0) }

function relist(rows, moved, kept) {
  if (moved.length === 0) return []
  var lo = Math.min.apply(null, moved), hi = Math.max.apply(null, moved)
  while (lo > 0 && inList(rows[lo - 1])) lo--
  while (hi < rows.length - 1 && inList(rows[hi + 1])) hi++
  var isMoved = {}
  if (!kept) for (var m = 0; m < moved.length; m++) isMoved[moved[m]] = true
  var last = []   // per level, the item before at that level, under the same parent
  var out = []
  for (var i = lo; i <= hi; i++) {
    var r = rows[i]
    if (!listy(r)) { if (!inList(r)) last = []; continue }
    var L = r.level
    last.length = L + 1
    var prev = last[L]
    var kind = r.kind
    if (isMoved[i] && prev && kind !== "task" && prev.kind !== "task" && prev.kind !== kind) kind = prev.kind
    var want
    if (kind === "ordered") {
      var own = r.kind === "ordered" ? r.marker.match(/^(\d+)([.)])(\s*)$/) : null
      var delim = own ? own[2] : (prev && prev.delim) || "."
      var n = prev && prev.kind === "ordered" ? prev.num + 1 : (own && !isMoved[i] ? parseInt(own[1], 10) : 1)
      want = n + delim + (own ? own[3] : " ")
      last[L] = { kind: "ordered", num: n, delim: delim }
    } else if (kind === "bullet") {
      want = r.kind === "bullet" ? r.marker : (prev && prev.marker ? prev.marker : "- ")
      last[L] = { kind: "bullet", marker: want }
    } else {
      want = r.marker
      last[L] = { kind: "task" }
    }
    if (want !== r.marker) out.push({ line: i, marker: want })
  }
  return out
}

// The row holding text offset `pos` (a line's end belongs to the line).
function rowAt(rows, pos) {
  for (var i = rows.length - 1; i >= 0; i--) if (rows[i].start <= pos) return i
  return 0
}

// Where in a row's body an offset lands; an offset inside the lifted prefix
// lands at the start of the body.
function columnIn(row, pos) {
  return Math.max(0, Math.min(row.body.length, pos - row.start - row.prefixLen))
}

// The next row a cursor moving `dir` (+1 / -1) lands on. A blank line is
// a place like any other (2026-12-05: they were skipped, so the arrows
// could not count them); an empty private head is passed over.
// `shown` (optional): a flag per row, false for a folded one (Focus.js),
// which is passed over too.
function nextTextRow(rows, i, dir, shown) {
  var out = function (k) { return !!shown && !shown[k] }
  var j = i + dir
  while (j >= 0 && j < rows.length && (sunkHead(rows[j]) || out(j))) j += dir
  return j >= 0 && j < rows.length ? j : -1
}

// A private callout's own `> [!private]` line with nothing written on it:
// drawn as the top edge of the sunk paper, not as a line (NoteEditor), so
// the arrows pass over it as they pass over a blank line (2026-11-13) —
// standing on it opened an empty line at the top of the paper.
function sunkHead(r) {
  return r.kind === "calloutHead" && !!r.priv && r.body.trim() === ""
}

// What Enter carries to the next line: the list marker (a ticked box comes
// back unticked, a number counts up) or the quote marker. Empty when the
// line is not a list item or a quote. Any other line inside a quote — a
// heading in a private block, say — carries the quote, so Enter after
// `> # Tonight` stays in the block (2026-11-13: it fell out of it).
function continuation(row) {
  if (row.kind === "quote") return row.indent + row.marker
  if (row.kind === "task") return row.indent + row.marker.replace(/\[[xX]\]/, "[ ]")
  if (row.kind === "bullet") return row.indent + row.marker
  if (row.kind === "ordered") {
    var m = row.marker.match(/^(\d+)([.)])(\s*)$/)
    return row.indent + (parseInt(m[1], 10) + 1) + m[2] + m[3]
  }
  if (row.kind === "calloutHead") return row.indent + "> "
  return row.quoteLead || ""
}

// Ctrl+Left / Ctrl+Right inside a line's words: where the next word starts
// (dir +1, past the end of this one) or where this or the previous word
// starts (dir -1). A word is anything that is not space or punctuation, so
// "ação", "Übung" and "año" are one word each.
var SEP_RE = /[\s.,;:!?()\[\]{}"'`<>\/\\|@#*_~=+–—-]/

// With `ends`, forward lands at the end of the word, as Opt+→ does on a
// Mac (Shortcuts.js macText), not at the start of the next one.
function wordStep(text, col, dir, ends) {
  var i = col
  if (dir > 0 && ends) {
    while (i < text.length && SEP_RE.test(text.charAt(i))) i++
    while (i < text.length && !SEP_RE.test(text.charAt(i))) i++
  } else if (dir > 0) {
    while (i < text.length && !SEP_RE.test(text.charAt(i))) i++
    while (i < text.length && SEP_RE.test(text.charAt(i))) i++
  } else {
    while (i > 0 && SEP_RE.test(text.charAt(i - 1))) i--
    while (i > 0 && !SEP_RE.test(text.charAt(i - 1))) i--
  }
  return i
}

// The word at `col` (or the one just before it), as [a, b): what a drag
// after a double-click grows by. Between words, nothing: { a: col, b: col }.
function wordAt(text, col) {
  var a = col, b = col
  while (a > 0 && !SEP_RE.test(text.charAt(a - 1))) a--
  while (b < text.length && !SEP_RE.test(text.charAt(b))) b++
  return { a: a, b: b }
}
