// Mention — `@`'s one list of projects, papers and notes, ranked
// (docs/zotero.md, "One @"; the canvas "One @: finding the right thing",
// 2026-12-06). Pedro: "I would have @ for everything but we need a very
// good way of knowing how to search and find the right thing at the right
// time."
//
// What lifts a row, strongest first:
//   1. how well it matches: the start of a key, tag or name; the start of
//      a word (an author, a title word); letters inside a word; the letters
//      in order ("gero96" finds gero1996design), only when nothing matches
//      better;
//   2. already in this note: cited, linked or tagged here;
//   3. this note's projects: their papers, the notes in their folder;
//   4. lately: what was picked with @ (or a project reached), fading over
//      two weeks;
//   5. nearby: a note in this note's folder.
// Archived projects sink. Ties go to the shorter name, then A to Z.
// With nothing typed only what this moment points at is offered.
.pragma library
.import "Switch.js" as Switch

var DAY = 86400000
var FADE = 14 * DAY

function inOrder(q, s) {
  var at = 0
  for (var i = 0; i < q.length; i++) {
    at = s.indexOf(q.charAt(i), at)
    if (at < 0) return false
    at++
  }
  return true
}

// 0 a name starts with q, 1 a word starts with it, 2 it is inside one,
// 3 its letters come in order in a name (three or more); -1 no match.
// Several words typed: each must match ("moser 2026"; as one string it
// matched nothing but letters in order), and the row is as good as its
// worst one, a half worse when the first word typed only matches inside
// it (the paper above a meeting note named 2026-10-28_moser).
function quality(q, names, words) {
  q = q.trim()
  if (q === "") return 0
  var parts = q.split(/\s+/)
  if (parts.length > 1) {
    var worst = 0
    for (var p = 0; p < parts.length; p++) {
      var m = quality(parts[p], names, words)
      if (m < 0) return -1
      worst = Math.max(worst, m)
    }
    return worst + (quality(parts[0], names, words) > 0 ? 0.5 : 0)
  }
  var i, j
  for (i = 0; i < names.length; i++) if (names[i].indexOf(q) === 0) return 0
  var all = names.concat(words)
  for (i = 0; i < all.length; i++) {
    var ws = all[i].split(/[^a-z0-9]+/)
    for (j = 0; j < ws.length; j++) if (ws[j] !== "" && ws[j].indexOf(q) === 0) return 1
  }
  for (i = 0; i < all.length; i++) if (all[i].indexOf(q) >= 0) return 2
  if (q.length >= 3) for (i = 0; i < names.length; i++) if (inOrder(q, names[i])) return 3
  return -1
}

var WEIGHT = [0, 2, 6, 10]

// "just now", "5 min ago", "2h ago", "yesterday", "3 days ago".
function ago(ms) {
  if (ms < 120000) return "just now"
  if (ms < 3600000) return Math.round(ms / 60000) + " min ago"
  if (ms < DAY) return Math.round(ms / 3600000) + "h ago"
  if (ms < 2 * DAY) return "yesterday"
  return Math.round(ms / DAY) + " days ago"
}

// The candidates, each { kind: "project"|"paper"|"note", id, names, words,
// name } plus what it carries (tag, paper, rel). `ctx`:
//   here    { id: true }   in this note already (#tag, @key, note rel)
//   tags    [tag]          this note's tags, lowercased
//   used    { id: ms }     when it was last picked or reached
//   folder  "dir"          this note's folder
//   now     ms
// Returns [{ item, why, score }] best first, at most `max`.
function rank(cands, query, ctx, max) {
  var q = Switch.fold(query || "")
  var here = ctx.here || {}, used = ctx.used || {}, now = ctx.now || Date.now()
  var mine = {}
  for (var t = 0; t < (ctx.tags || []).length; t++) mine[String(ctx.tags[t]).toLowerCase()] = true
  var out = []
  for (var i = 0; i < cands.length; i++) {
    var c = cands[i]
    var m = quality(q, c.names, c.words)
    if (m < 0) continue
    var score = WEIGHT[Math.floor(m)] + (m % 1 ? 1 : 0), why = "", lifted = false
    if (here[c.id]) {
      score -= 6; lifted = true
      why = c.kind === "paper" ? "cited above" : c.kind === "note" ? "linked above" : "this note's project"
    } else {
      var inTag = ""
      if (c.kind === "paper") inTag = (c.projects || []).filter(function (x) { return mine[String(x).toLowerCase()] })[0] || ""
      else if (c.kind === "note") inTag = (c.folders || []).filter(function (x) { return mine[x] })[0] || ""
      if (inTag !== "") { score -= 3; lifted = true; why = "in #" + inTag }
    }
    var at = used[c.id]
    if (at && now - at < FADE) {
      // A project reached lately is lifted among matches, but with nothing
      // typed the projects keep the sidebar's order (Tags.byUse already
      // weighs use), so `@` alone lists them as the sidebar does.
      score -= 4 * (1 - (now - at) / FADE); if (c.kind !== "project") lifted = true
      if (why === "") why = (c.kind === "project" ? "reached " : "used ") + ago(now - at)
    }
    if (c.kind === "note" && ctx.folder !== undefined && c.dir === ctx.folder) score -= 1
    if (c.archived) { score += 20; if (why === "") why = "archived" }
    // Nothing typed: only what this moment points at.
    if (q === "" && !lifted) continue
    out.push({ item: c, why: why, score: score, m: m })
  }
  // Letters in order are a last resort (2026-12-06, Pedro, `@moser`
  // offering "Motivation Letter…" and "non-microsoft-benchmark"): only
  // when nothing matches better.
  if (out.some(function (r) { return r.m < 3 })) out = out.filter(function (r) { return r.m < 3 })
  out.sort(function (a, b) {
    return a.score - b.score || a.item.name.length - b.item.name.length || (a.item.name < b.item.name ? -1 : a.item.name > b.item.name ? 1 : 0)
  })
  return out.slice(0, max || 8)
}

// A project, a paper (from `longhand-read cites`) and a note (its vault
// path) as candidates.
function project(p) {
  return { kind: "project", id: "#" + String(p.tag).toLowerCase(), tag: p.tag, project: p, archived: !!p.archived,
           name: String(p.tag), names: [Switch.fold(p.tag)], words: [Switch.fold(p.name || "")] }
}
function paper(p) {
  var names = [Switch.fold(p.key)].concat((p.aliases || []).map(Switch.fold))
  // As it is cited, "Moser et al. 2023": a name of its own, not just words.
  if (p.label && p.label !== p.key) names.push(Switch.fold(p.label))
  var authors = Array.isArray(p.authors) ? p.authors.join(" ") : String(p.authors || "")
  return { kind: "paper", id: "@" + p.key, paper: p, projects: p.projects || [],
           name: String(p.label || p.key), names: names, words: [Switch.fold(p.label + " " + authors + " " + p.year + " " + p.title)] }
}
function note(rel) {
  var slash = rel.lastIndexOf("/")
  var dir = slash < 0 ? "" : rel.substring(0, slash)
  var name = rel.substring(slash + 1).replace(/\.md$/i, "")
  return { kind: "note", id: rel, rel: rel, name: name, dir: dir,
           folders: dir === "" ? [] : Switch.fold(dir).split("/"),
           names: [Switch.fold(name)], words: [Switch.fold(dir)] }
}

// What is being called at the end of `before` (a line up to the cursor):
// { lead, sign, query, several }, or null. Only at a word's start, so an
// address ("a@b") is never a call. `#` is a tag, one word. `@` reads
// accented letters, and on past a space up to four words (2026-12-09: rank
// matched "@müller" and "@moser 2026", but the box closed at the ü and the
// space); whether a space goes on is the box's to say (`several`).
var WORD = "[\\w\\/\\-\\u00C0-\\u024F\\u1E00-\\u1EFF]"
var AT_RE = new RegExp("(^|\\s)(@)((?:" + WORD + "+ ){0,3}" + WORD + "*)$")
function typed(before) {
  var s = String(before)
  var m = s.match(/(^|\s)(#)([\w\/-]*)$/) || s.match(AT_RE)
  if (!m) return null
  return { lead: m[1], sign: m[2], query: m[3], several: m[2] === "@" && m[3].indexOf(" ") >= 0 }
}
