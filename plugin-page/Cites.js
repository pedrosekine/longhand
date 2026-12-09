// Cites — citations of papers, `[@key]`, read in a line and offered while
// writing (docs/zotero.md, "Citing", 2026-12-06).
//
// A citation is Pandoc's bracketed form, which is what the export hands to
// Pandoc and Overleaf reads as \cite:
//   [@gero1996design]                    one paper
//   [@eckert2003can, p. 3]               with a locator
//   [see @gero1996design; @dorst2011core]  several, with words around
//   [-@gero1996design]                   the year alone (the name is in the sentence)
// In the text (2026-12-09, the last Zotero step): a bare `@key` is Pandoc's
// narrative citation, printed "Gero (1996)", its page after it in brackets:
//   @gero1996design argues            Gero (1996) argues
//   @gero1996design [p. 3] argues      Gero (1996, p. 3) argues
// Only a key the library knows is one (`knowKeys`): `@` at a word's start
// calls a project while writing, and people write handles and addresses,
// which stay words. The export reads the same (agent/cites.py). A link is a
// file and a citation a paper (Pedro, 2026-12-05): `[[x]]` and `[text](url)`
// are never read as citations.
//
// Keys are Pandoc's, read as the export reads them (agent/cites.py, KEY):
// a letter, digit or _ first, any script's letters too (müller2020), then
// those, with single :.#$%&-+?<>~/ between them: never ending in
// punctuation, never two together (`@key--and` is the key `key`). Case
// counts.
//
// Drawn (Emph.js), a citation is its own words with `[` and `]` shown as
// round brackets, `@` (and `-@`'s dash) drawn to nothing, in the citation
// colour, so every letter stays where it is on disk and the cursor, a
// selection and search keep their places. With the cursor in it, it is
// drawn as written.
.pragma library

// Python's \w, as near as a QML regex comes (it has no \p{L}): ASCII
// letters, digits and _, and every script's letters, leaving out the
// blocks of punctuation and symbols.
var WORD = "A-Za-z0-9_\u00AA\u00B5\u00BA\u00C0-\u00D6\u00D8-\u00F6\u00F8-\u1FFF\u2C00-\u2DFF\u3040-\uD7FF"
  + "\uF900-\uFDFF\uFE70-\uFEFC\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A\uFF66-\uFFDC"
var KEY_BODY = "[" + WORD + ":.#$%&+?<>~/-]"
var KEY = "[" + WORD + "](?:[" + WORD + "]|[:.#$%&+?<>~/-](?=[" + WORD + "]))*"
// A bare @key in the text: after a space, a bracket or a line's start, never
// inside a word (an address) or after a backslash.
var BARE = new RegExp("(^|[^" + WORD + "@\\\\\\[\\-])@(" + KEY + ")", "g")
// Its page, in brackets right after it: ` [p. 3]`, no @ inside.
var AFTER = /^ ?\[([^\[\]@\n]*)\](?![(\[])/
// Which keys the library has, for a bare @key (the page sets it as the
// library is read; until then none is one).
var KNOWN = null
// Moves with KNOWN, so what was read with the old keys is read again (Emph's memo).
var VERSION = 0
function knowKeys(fn) { KNOWN = fn || null; VERSION++ }

// One bracket holding at least one @key: never `[[`, never a markdown
// link's text (`](`), never an image's (`![`).
var GROUP = /\[([^\[\]\n]*)\]/g
// A key in it: after anything but a letter, an @ or a backslash, as the
// export has it.
var ITEM = new RegExp("(^|[^" + WORD + "@\\\\])(-?)@(" + KEY + ")", "g")

// A key as Pandoc reads it: trailing punctuation is the sentence's.
function trimKey(k) { return String(k).replace(/[:.#$%&+?<>~/-]+$/, "") }

// The citations of a line, in order: { at, end, kind: "cite", keys:
// [{ key, at, end, mark }], inner: [at, end] }. `at`/`end` are the bracket's
// own; each key's `mark` is where its `@` (or `-@`) starts. Ranges are
// columns of `s`.
function inLine(s) {
  s = String(s)
  var out = []
  if (s.indexOf("@") < 0) return out
  GROUP.lastIndex = 0
  var m
  while ((m = GROUP.exec(s)) !== null) {
    var at = m.index, end = at + m[0].length
    if (s.charAt(at - 1) === "[" || s.charAt(end) === "]" || s.charAt(end) === "(" || s.charAt(at - 1) === "!") continue
    var body = m[1], keys = []
    ITEM.lastIndex = 0
    var k
    while ((k = ITEM.exec(body)) !== null) {
      var key = trimKey(k[3])
      if (key === "") continue
      var mark = at + 1 + k.index + k[1].length
      var kat = mark + k[2].length + 1
      keys.push({ key: key, at: kat, end: kat + key.length, mark: mark })
      ITEM.lastIndex = k.index + k[1].length + k[2].length + 1 + key.length
    }
    if (keys.length === 0) continue
    out.push({ at: at, end: end, kind: "cite", keys: keys, inner: [at + 1, end - 1], target: "", heading: "", url: "" })
  }
  if (KNOWN === null) return out
  var groups = out.slice()
  // A link's or an image's own words, `[Read @key](url)`: the export writes
  // their @ as text (agent/cites.py), so a bare key there is no citation.
  var LINKED = /\[[^\[\]\n]*\]\(/g, l
  while ((l = LINKED.exec(s)) !== null) groups.push({ at: l.index, end: l.index + l[0].length })
  BARE.lastIndex = 0
  var b
  while ((b = BARE.exec(s)) !== null) {
    var markAt = b.index + b[1].length
    var bkey = trimKey(b[2])
    BARE.lastIndex = markAt + 1 + Math.max(1, bkey.length)
    if (bkey === "" || !KNOWN(bkey)) continue
    if (groups.some(function (g) { return markAt >= g.at && markAt < g.end })) continue
    var kend = markAt + 1 + bkey.length
    var tail = AFTER.exec(s.substring(kend))
    var cend = tail ? kend + tail[0].length : kend
    out.push({ at: markAt, end: cend, kind: "cite", narrative: true, keys: [{ key: bkey, at: markAt + 1, end: kend, mark: markAt }],
               inner: [markAt + 1, kend], locator: tail ? String(tail[1]).trim() : "", target: "", heading: "", url: "" })
    if (tail) BARE.lastIndex = cend
  }
  out.sort(function (x, y) { return x.at - y.at })
  return out
}

// A citation as it reads (2026-12-06, Pedro's pick, sketch C): as the
// paper will print it, "(Eckert and Clarkson 2003, p. 3)", "(see Gero 1996;
// Dorst 2011)", the year alone for `-@`. `paperOf(key)` gives the paper
// (its `label` "Authors Year", its `year`), null when the library has
// none: that key is shown as written, `faint`. Pieces in order, each
// { text, faint }.
function shown(s, c, paperOf) {
  s = String(s)
  // In the text: "Gero (1996)", its page in the brackets, "Gero (1996, p. 3)".
  if (c.narrative) {
    var np = paperOf ? paperOf(c.keys[0].key) : null
    if (!np) return [{ text: c.keys[0].key, faint: true }]
    var who = np.authors || String(np.label || "").replace(/\s*\d{4}[a-z]?$/, "") || c.keys[0].key
    var when = [np.year || "n.d."].concat(c.locator ? [c.locator] : []).join(", ")
    return [{ text: who + " (" + when + ")", faint: false }]
  }
  var out = [{ text: "(", faint: false }], pos = c.at + 1
  for (var i = 0; i < c.keys.length; i++) {
    var k = c.keys[i]
    var p = paperOf ? paperOf(k.key) : null
    var yearOnly = s.charAt(k.mark) === "-"
    if (k.mark > pos) out.push({ text: s.substring(pos, k.mark), faint: false })
    out.push(p ? { text: yearOnly ? (p.year || p.label || k.key) : (p.label || k.key), faint: false } : { text: k.key, faint: true })
    pos = k.end
  }
  if (c.end - 1 > pos) out.push({ text: s.substring(pos, c.end - 1), faint: false })
  out.push({ text: ")", faint: false })
  return out
}
function shownText(pieces) { return pieces.map(function (x) { return x.text }).join("") }

// The key of a citation nearest a column: the one the column is in, else
// the first.
function keyAt(c, col) {
  for (var i = 0; i < c.keys.length; i++) if (col >= c.keys[i].mark && col <= c.keys[i].end) return c.keys[i]
  return c.keys[0]
}

// The page a citation names (`p. 3`, `pp. 3-4`, `page 3`), 0 when none.
function pageOf(s, c, key) {
  if (c.narrative) {
    var nm = /\b(?:pp?\.|pages?)\s*(\d+)/i.exec(c.locator || "")
    return nm ? parseInt(nm[1], 10) : 0
  }
  var after = String(s).substring(key.end, c.end - 1).split(";")[0]
  var m = /\b(?:pp?\.|pages?)\s*(\d+)/i.exec(after)
  return m ? parseInt(m[1], 10) : 0
}

// What is being written as a key, with the cursor at `col` of `s`: inside
// an open bracket, right after `[@`, `; @`, `[-@`… Gives { mark (the @'s
// column), query (the letters typed after it), end (where the key being
// written ends, past the cursor too), closed (a `]` closes the bracket
// further on) }, or null.
function queryAt(s, col) {
  s = String(s)
  var before = s.substring(0, col)
  var open = before.lastIndexOf("[")
  if (open < 0 || before.lastIndexOf("]") > open || s.charAt(open - 1) === "[" || s.charAt(open - 1) === "!") return null
  var m = new RegExp("(^|[\\s;\\[])-?@(" + KEY_BODY + "*)$").exec(before)
  if (!m || m.index < open) return null
  var mark = col - m[2].length - 1
  var tail = new RegExp("^" + KEY_BODY + "*").exec(s.substring(col))[0]
  var rest = s.substring(col + tail.length)
  var close = rest.indexOf("]"), reopen = rest.indexOf("[")
  return { mark: mark, query: m[2], end: col + tail.length, closed: close >= 0 && (reopen < 0 || close < reopen) }
}

// The papers for a query, best first: every word of it in the key, the
// authors, the year or the title; a key or a name that starts with it
// first; the note's projects' papers (`tags`, lower case) before the rest.
// Each { paper, mine }. At most `max`.
function match(papers, query, tags, max) {
  var words = String(query || "").toLowerCase().split(/[^a-z0-9À-ɏ]+/).filter(function (w) { return w !== "" })
  var mine = {}
  for (var t = 0; t < (tags || []).length; t++) mine[String(tags[t]).toLowerCase()] = true
  var out = []
  for (var i = 0; i < (papers || []).length; i++) {
    var p = papers[i]
    var hay = (p.key + " " + (p.aliases || []).join(" ") + " " + p.label + " " + p.title + " " + p.year).toLowerCase()
    var ok = true
    for (var w = 0; w < words.length && ok; w++) ok = hay.indexOf(words[w]) >= 0
    if (!ok) continue
    var inMine = (p.projects || []).some(function (x) { return mine[String(x).toLowerCase()] })
    var q = words.join("")
    var score = (inMine ? 0 : 4)
      + (q === "" || p.key.toLowerCase().indexOf(q) === 0 ? 0 : String(p.label).toLowerCase().indexOf(words[0] || "") === 0 ? 1 : 2)
    out.push({ paper: p, mine: inMine, score: score })
  }
  out.sort(function (a, b) {
    return a.score - b.score || (String(a.paper.label).toLowerCase() < String(b.paper.label).toLowerCase() ? -1 : 1)
  })
  return out.slice(0, max || 8).map(function (x) { return { paper: x.paper, mine: x.mine } })
}

// {key: paper} for a list from `longhand-read cites`, old keys too.
function index(papers) {
  var out = {}
  for (var i = 0; i < (papers || []).length; i++) {
    var p = papers[i]
    out[p.key] = p
    for (var a = 0; a < (p.aliases || []).length; a++) if (!out[p.aliases[a]]) out[p.aliases[a]] = p
  }
  return out
}
