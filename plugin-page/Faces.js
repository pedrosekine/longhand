// Faces.js — the faces installed, one row a family (2026-12-05).
//
// Qt names every face a font file declares as its own family, so one
// design came as six rows: "CaskaydiaMono Nerd Font", its "Mono" and
// "Propo", and the same three again as "NF", "NFM" and "NFP"; Windows'
// "Segoe UI Light" and "Semibold" beside "Segoe UI"; Noto as a hundred
// scripts. Here they are one row each, under the family's own name, and
// the variants are still found by a word only they have ("propo").
//
// At the top, "System": the face the desktop draws in, followed as it
// changes (Page.qml, systemFace). Then the page's own (""), then the rest.
// Pure; the page keeps the list (Page.qml, fontList).
.pragma library

var SYSTEM = "system"

// The words a family's variants add to its name: weights, widths, slopes,
// optical sizes. Only at the end of a name, and never the whole of it.
var STYLE = ["thin", "hairline", "light", "semilight", "demilight", "book", "regular", "normal",
  "medium", "semibold", "demibold", "bold", "extrabold", "ultrabold", "black", "heavy",
  "extrablack", "ultrablack", "extralight", "ultralight",
  "condensed", "semicondensed", "extracondensed", "ultracondensed", "cond", "narrow",
  "compressed", "expanded", "semiexpanded", "extended", "wide",
  "italic", "oblique",
  "text", "display", "caption", "small", "subhead", "headline"]
// The first half of "Extra Light", "Semi Bold": taken only after a style word.
var HALF = ["extra", "ultra", "semi", "demi"]
// Scripts a family is cut again for ("IBM Plex Sans Arabic", "Noto Sans CJK JP").
var SCRIPT = ["arabic", "hebrew", "thai", "devanagari", "bengali", "tamil", "telugu", "gujarati",
  "gurmukhi", "kannada", "malayalam", "sinhala", "armenian", "georgian", "ethiopic", "khmer",
  "lao", "myanmar", "tibetan", "cjk", "jp", "kr", "sc", "tc", "hk", "cyrillic", "greek"]

// The family a face belongs to, as a key (and a name, where no face has it).
function familyOf(face) {
  var name = String(face || "").replace(/\s+/g, " ").trim()
  // Noto: every "Noto Sans <script>" is Noto Sans, drawn for that script.
  var noto = /^Noto (Sans|Serif)( Mono)?\b/.exec(name)
  if (noto) return "Noto " + noto[1] + (noto[2] || "")
  var words = name.split(" ")
  var took = false
  // Windows' older names stop at 31 characters: "Bahnschrift SemiBold
  // SemiConden" ends in a style word cut short.
  if (name.length === 31 && words.length > 1) {
    var cut = words[words.length - 1].toLowerCase()
    if (cut.length >= 4 && STYLE.some(function (s) { return s.indexOf(cut) === 0 && s !== cut })) { words.pop(); took = true }
  }
  while (words.length > 1) {
    var w = words[words.length - 1].toLowerCase()
    if (STYLE.indexOf(w) >= 0 || SCRIPT.indexOf(w) >= 0 || /^\d+pt$/.test(w) || (took && HALF.indexOf(w) >= 0)) {
      words.pop()
      took = true
    } else break
  }
  name = words.join(" ")
  // Nerd Fonts: "X NF", "X NFM", "X NFP", "X Nerd Font Mono", "… Propo".
  var nerd = /^(.+?) (?:Nerd Font(?: Mono| Propo)?|NF[MP]?)$/.exec(name)
  return nerd ? nerd[1] + " Nerd Font" : name
}

// How plainly a face is its family: the family's own name, then its
// Regular (or Text, Book), then the shortest.
function plainness(face, key) {
  var f = face.toLowerCase(), k = key.toLowerCase()
  if (f === k) return 0
  if (/ (regular|text|book|normal)$/.test(f) && f.replace(/ \w+$/, "") === k) return 1
  return 2
}

// [{ name, face, members }] in the order first met: `face` is what is
// taken (the family's own name where a face has it, else its shortest).
function families(faces) {
  var byKey = {}, out = []
  for (var i = 0; i < faces.length; i++) {
    var f = faces[i]
    var key = familyOf(f).toLowerCase()
    var g = byKey[key]
    if (!g) {
      g = byKey[key] = { key: familyOf(f), members: [] }
      out.push(g)
    }
    if (g.members.indexOf(f) < 0) g.members.push(f)
  }
  return out.map(function (g) {
    var face = g.members[0]
    for (var j = 1; j < g.members.length; j++) {
      var m = g.members[j], a = plainness(m, g.key), b = plainness(face, g.key)
      if (a < b || (a === b && m.length < face.length)) face = m
    }
    return { name: g.members.length > 1 && face.toLowerCase() !== g.key.toLowerCase() ? g.key : face, face: face, members: g.members }
  })
}

function matches(text, words) {
  var low = String(text).toLowerCase()
  return words.every(function (w) { return low.indexOf(w) >= 0 })
}

// The picker's rows: [{ face, label, more, members }]. `face` is what Enter
// keeps in settings.json: SYSTEM, "" (the page's own), or a family's face.
// Nothing typed: System, the page's own (when `own`), then a row a family.
// Typed: a family whose name has every word, else each of its faces that
// has them. A variant in use ("Segoe UI Light") has a row of its own under
// its family's, where the list opens, so Enter there keeps it and the
// family's own face ("Segoe UI") is still a row away. Until 2026-12-09 it
// stood in for its family, and the family's own face could not be had
// again, not even by its name.
function rows(faces, opts) { return rowsOf(families(faces), opts) }

// The same from families() already made: the page groups the faces once,
// as the list opens, not at every letter typed.
function rowsOf(groups, opts) {
  opts = opts || {}
  var words = String(opts.query || "").toLowerCase().split(/\s+/).filter(function (w) { return w !== "" })
  var out = []
  if (words.length === 0) {
    out.push({ face: SYSTEM, label: "System", more: 0, members: [] })
    if (opts.own !== false) out.push({ face: "", label: "The page's own", more: 0, members: [] })
  } else if (matches("System", words)) out.push({ face: SYSTEM, label: "System", more: 0, members: [] })
  var fams = groups || []
  if (opts.mono) {
    var isMono = function (g) { return opts.mono.test(g.name) || g.members.some(function (m) { return opts.mono.test(m) }) }
    fams = fams.filter(isMono).concat(fams.filter(function (g) { return !isMono(g) }))
  }
  var limit = opts.limit || 400
  for (var i = 0; i < fams.length && out.length < limit; i++) {
    var g = fams[i]
    if (words.length === 0 || matches(g.name, words)) {
      out.push({ face: g.face, label: g.name, more: g.members.length - 1, members: g.members })
      if (opts.inUse && opts.inUse !== g.face && g.members.indexOf(opts.inUse) >= 0 && out.length < limit)
        out.push({ face: opts.inUse, label: opts.inUse, more: 0, members: [opts.inUse] })
      continue
    }
    for (var j = 0; j < g.members.length && out.length < limit; j++)
      if (matches(g.members[j], words)) out.push({ face: g.members[j], label: g.members[j], more: 0, members: [g.members[j]] })
  }
  return out
}

// Where the list opens: on the row that is the face in use, else the one
// that holds it.
function indexOf(list, face) {
  for (var i = 0; i < list.length; i++)
    if (list[i].face === face) return i
  for (var j = 0; j < list.length; j++)
    if (list[j].members.indexOf(face) >= 0) return j
  return -1
}
