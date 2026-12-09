// Find.js — what find in the note matches, and where (2026-12-09).
//
// Find reads a line as it is drawn (NoteEditor.drawnWords): the markers
// drawn to nothing are left out, and a citation or a link drawn as a
// paper reads as what it shows, "Gero 1996", as well as its key. Each
// character of those words keeps the span of the line it stands for
// (`at`, `to`): a letter its own one, a label's every letter the whole
// citation, so a match there marks the citation.
//
// Case and accents are let go of both ways: "uber" finds "Über" and
// "über" finds "Uber". A letter is folded on its own, so a letter written
// with its accent apart (U and a combining ¨) folds too, and every place
// still maps back to the text.
.pragma library

var MARKS = /[̀-ͯ]/g

// The words folded: { text, from } where from[k] is the index in `s` of
// the folded text's k-th character.
function fold(s) {
  s = String(s || "")
  var text = "", from = []
  for (var i = 0; i < s.length; i++) {
    var c = s.charAt(i)
    var f = c.toLowerCase()
    if (/[^\u0000-\u007f]/.test(f)) f = f.normalize("NFD").replace(MARKS, "")
    for (var k = 0; k < f.length; k++) { text += f.charAt(k); from.push(i) }
  }
  return { text: text, from: from }
}

// What is looked for, as it is compared.
function folded(q) { return fold(q).text }

// Every match of `q` in a line's words, { text, at, to } (`at`/`to` the
// span of the line each character stands for; without them a character is
// its own place): [{ a, b }] in the line's columns, in order. The same
// span found twice — a citation's label and its key — is one match.
function inWords(words, q) {
  var f = folded(q)
  var out = []
  if (f === "" || !words) return out
  var w = fold(words.text)
  var at = words.at, to = words.to
  for (var p = w.text.indexOf(f); p >= 0; p = w.text.indexOf(f, p + f.length)) {
    var first = w.from[p], last = w.from[p + f.length - 1]
    var a = at ? at[first] : first
    var b = to ? to[last] : at ? at[last] + 1 : last + 1
    var prev = out.length > 0 ? out[out.length - 1] : null
    if (prev && prev.a === a && prev.b === b) continue
    out.push({ a: a, b: b })
  }
  return out
}

// Whether the text a match covers is the words looked for and nothing
// else: no marker inside it and no citation behind a label. Only such a
// match is replaced, so a replace never cuts a bold word's ** or a link.
function plain(text, a, b, q) {
  return folded(String(text).slice(a, b)) === folded(q)
}
