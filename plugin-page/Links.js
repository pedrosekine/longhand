// Links — what a note points at, and where that is (docs/files.md,
// "Rendering", 2026-10-27).
//
// Three forms, as Obsidian writes them:
//   [[target]], [[target|alias]], [[target#heading]], [[#heading]],
//   [[target#^block]]                      a wikilink
//   ![[name.png]], ![[name.png|300]]       an embed (an image, here)
//   [text](path or url), ![alt](path)      a markdown link or image
//
// Resolving is Obsidian's rule, which is what the vault was written
// against: a target with a folder in it is a path from the vault's root; a
// bare name is matched by file name, case aside, and when several files
// share it the one at the vault's root wins (Obsidian's own, on purpose: a
// name means the same note everywhere), then the one in the note's own
// folder, else the shortest path.
// A markdown link's path is relative to the note (with %20 for spaces),
// else from the root. The index is a list of the vault's paths, read when a
// note first needs it (Page.qml); this file only reads and decides.
.pragma library

var IMAGE_RE = /\.(png|jpe?g|gif|webp|bmp|svg|avif)$/i
var WIKI_EMBED_LINE = /^!\[\[([^\]|#]+?)(?:\|([^\]]*))?\]\]\s*$/
var MD_IMAGE_LINE = /^!\[([^\]]*)\]\(\s*<?([^)>]+?)>?(?:\s+"([^"]*)")?\s*\)\s*$/

// A line that is only an image: { target, width, alt, wiki } or null.
// `width` is Obsidian's `|300` (or `|300x200`, of which the width counts).
function imageLine(line) {
  var t = String(line).trim(), m
  if ((m = t.match(WIKI_EMBED_LINE)) && IMAGE_RE.test(m[1].trim())) {
    var size = (m[2] || "").match(/^\s*(\d+)(?:x\d+)?\s*$/)
    return { target: m[1].trim(), width: size ? parseInt(size[1], 10) : 0, alt: size ? "" : (m[2] || "").trim(), wiki: true }
  }
  if ((m = t.match(MD_IMAGE_LINE)) && !/^[a-z]+:\/\//i.test(m[2]) && IMAGE_RE.test(m[2].trim())) {
    var alt = m[1].trim(), w = alt.match(/^(.*?)\|(\d+)$/)
    return { target: decode(m[2].trim()), width: w ? parseInt(w[2], 10) : 0, alt: w ? w[1].trim() : alt, wiki: false }
  }
  return null
}

// The links inside a line's words, in order, each with its place:
// { at, end, inner: [a, b], target, heading, kind: "wiki" | "md" | "embed",
//   url }. `inner` is what is shown when the link is drawn: the alias, else
// the target as written. An external url (`[text](https://…)`) is a link
// too, with `url` set; it is opened, never resolved.
function inLine(s) {
  s = String(s)
  var out = []
  var re = /(!?)\[\[([^\[\]\n]+?)\]\]|(!?)\[([^\[\]\n]*)\]\(\s*<?([^()\s>]+(?:\([^()\s]*\))?[^()\s>]*)>?(?:\s+"[^"]*")?\s*\)/g
  var m
  while ((m = re.exec(s)) !== null) {
    if (m[2] !== undefined) {
      var body = m[2], bar = body.indexOf("|")
      var target = bar >= 0 ? body.substring(0, bar) : body
      var hash = target.indexOf("#")
      var start = m.index + m[1].length + 2
      out.push({ at: m.index, end: m.index + m[0].length, kind: m[1] ? "embed" : "wiki",
                 inner: bar >= 0 ? [start + bar + 1, start + body.length] : [start, start + body.length],
                 target: (hash >= 0 ? target.substring(0, hash) : target).trim(),
                 heading: hash >= 0 ? target.substring(hash + 1).trim() : "", url: "" })
    } else {
      var text = m[4], dest = m[5]
      var open = m.index + m[3].length + 1
      var ext = /^[a-z][a-z0-9+.-]*:/i.test(dest)
      var h = ext ? -1 : dest.indexOf("#")
      out.push({ at: m.index, end: m.index + m[0].length, kind: m[3] ? "embed" : "md",
                 inner: text === "" ? [open, open] : [open, open + text.length],
                 target: ext ? "" : decode(h >= 0 ? dest.substring(0, h) : dest),
                 heading: h >= 0 ? decode(dest.substring(h + 1)) : "", url: ext ? dest : "" })
    }
  }
  return out
}

function decode(s) {
  try { return decodeURIComponent(s) } catch (e) { return s }
}

// The link holding column `col`, strictly inside it (its edges are the
// words around it), or null.
function at(links, col) {
  for (var i = 0; i < links.length; i++) if (col > links[i].at && col < links[i].end) return links[i]
  return null
}

// An absolute path: from `/` on Linux, or from a drive (`C:/…`, `C:\…`) on Windows.
function isAbs(path) {
  var p = String(path || "")
  return p.charAt(0) === "/" || /^[A-Za-z]:[\\/]/.test(p)
}

// A file's whole path as a file:// URL, each part encoded: "/home/…" is
// file:///home/…, and a path from a drive ("C:/Users/…", the vault on
// Windows) file:///C:/Users/…, its colon left as it is (2026-11-24: encoded,
// "file://C%3A/…" was a host Qt could not parse, and no PDF opened).
function fileUrl(path) {
  var p = String(path)
  var enc = function (s) { return s.split("/").map(encodeURIComponent).join("/") }
  if (/^[A-Za-z]:[\\/]/.test(p)) {
    p = p.replace(/\\/g, "/")
    return "file:///" + p.substring(0, 2) + enc(p.substring(2))
  }
  return "file://" + enc(p)
}

// A file:// URL back to a local path: `file:///home/…` → `/home/…`,
// and `file:///C:/…` (Windows) → `C:/…` without the leading slash.
function fromFileUrl(url) {
  var s = decode(String(url || "").replace(/^file:\/\//i, ""))
  return /^\/[A-Za-z]:\//.test(s) ? s.substring(1) : s
}

function folderOf(rel) { var i = rel.lastIndexOf("/"); return i < 0 ? "" : rel.substring(0, i) }
function baseOf(rel) { return rel.substring(rel.lastIndexOf("/") + 1) }

// Collapse `a/./b` and `a/x/../b`; null when it climbs out of the vault.
function normal(path) {
  var out = []
  var parts = path.split("/")
  for (var i = 0; i < parts.length; i++) {
    var p = parts[i]
    if (p === "" || p === ".") continue
    if (p === "..") { if (out.length === 0) return null; out.pop() }
    else out.push(p)
  }
  return out.join("/")
}

// The index: { paths: [rel], byName: { lowercased file name: [rel] } }.
function index(paths) {
  var byName = {}
  for (var i = 0; i < paths.length; i++) {
    var k = baseOf(paths[i]).toLowerCase()
    ;(byName[k] = byName[k] || []).push(paths[i])
  }
  return { paths: paths, byName: byName, all: makeSet(paths) }
}

function makeSet(paths) {
  var s = {}
  for (var i = 0; i < paths.length; i++) s[paths[i]] = true
  return s
}

// Where `target` (as written in the note at `from`) is, or "". `wiki`:
// Obsidian's name rule, with `.md` added when the name has no extension;
// else a path relative to the note, then from the root.
function resolve(idx, target, from, wiki) {
  if (!idx || target === "") return ""
  var dir = folderOf(from)
  if (!wiki) {
    var rel = normal((dir === "" ? "" : dir + "/") + target)
    if (rel !== null && idx.all[rel]) return rel
    var root = normal(target)
    return root !== null && idx.all[root] ? root : ""
  }
  var name = /\.[A-Za-z0-9]+$/.test(baseOf(target)) ? target : target + ".md"
  if (name.indexOf("/") >= 0) {
    var exact = normal(name)
    if (exact !== null && idx.all[exact]) return exact
    // Obsidian also accepts a partial path that ends a real one.
    var tail = "/" + name.toLowerCase()
    var hits = idx.paths.filter(function (p) { return ("/" + p.toLowerCase()).slice(-tail.length) === tail })
    return shortest(hits, dir)
  }
  return shortest(idx.byName[name.toLowerCase()] || [], dir)
}

function shortest(hits, dir) {
  if (hits.length === 0) return ""
  for (var r = 0; r < hits.length; r++) if (hits[r].indexOf("/") < 0) return hits[r]
  for (var i = 0; i < hits.length; i++) if (folderOf(hits[i]) === dir) return hits[i]
  return hits.slice().sort(function (a, b) { return a.length - b.length || (a < b ? -1 : 1) })[0]
}

// A heading as a link names it (Obsidian, 2026-11-28): its words without
// the markup around them — emphasis, code, a link's shown text for the
// link, the characters a heading's link leaves out (# | ^ : %) — case and
// runs of spaces aside. Both sides are read the same way, so `## **Plan**`
// is reached by [[note#Plan]], and "# Week 3 #essay" by [[note#Week 3 essay]].
function headingKey(s) {
  return String(s)
    .replace(/\[\[(?:[^\]|]*\|)?([^\]]*)\]\]/g, "$1")
    .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/[*_`~=#|^:%\[\]]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .toLowerCase()
}

// The heading row a link's heading names, or null. As written whole first;
// then Obsidian's nested form, [[note#Part#Sub]]: the last part, under the
// ones before it when they are there in order, else the last part anywhere.
function headingRow(rows, heading) {
  var isHead = function (r, key) { return r.kind === "heading" && headingKey(r.body) === key }
  var whole = headingKey(heading)
  if (whole === "") return null
  for (var i = 0; i < rows.length; i++) if (isHead(rows[i], whole)) return rows[i]
  var parts = String(heading).split("#").map(headingKey).filter(function (p) { return p !== "" })
  if (parts.length < 2) return null
  var from = 0, found = null
  for (var k = 0; k < parts.length; k++) {
    found = null
    for (var j = from; j < rows.length; j++) if (isHead(rows[j], parts[k])) { found = rows[j]; from = j + 1; break }
    if (!found) break
  }
  if (found) return found
  var last = parts[parts.length - 1]
  for (var n = 0; n < rows.length; n++) if (isHead(rows[n], last)) return rows[n]
  return null
}

// A note as the note beside shows it, to read (2026-12-09, the review: it
// showed the markdown as written, its [[links]], citations, front matter
// and ^block ids, and nothing in it could be followed): markdown again,
// for Qt's own rendering, with
//   the front matter left out;
//   [[target#heading|alias]] as [alias](wiki:…), followed by the page;
//   [text](note.md) as [text](md:…), a web link as it is;
//   ![[picture.png]] as its name, in italics;
//   a citation as it reads, [(Gero 1996)](cite:gero1996) (`cites(line)`:
//   [{ at, end, key, text }], from Cites.js, given by the page);
//   a callout's [!kind] as its title, in bold; a block's ^id gone;
// nothing inside fenced code or `inline code` touched. Its lines are the
// note's, less the front matter.
function readable(text, cites) {
  var lines = String(text || "").split("\n")
  if (lines[0] === "---") {
    for (var e = 1; e < lines.length; e++) if (lines[e] === "---" || lines[e] === "...") { lines = lines.slice(e + 1); break }
  }
  var fence = ""
  var esc = function (s) { return String(s).replace(/([\[\]\\])/g, "\\$1") }
  var href = function (kind, target, heading) { return kind + ":" + encodeURIComponent(target + (heading ? "#" + heading : "")) }
  for (var i = 0; i < lines.length; i++) {
    var l = lines[i]
    var f = /^\s*(```|~~~)/.exec(l)
    if (f) { if (fence === "") fence = f[1]; else if (f[1] === fence) fence = ""; continue }
    if (fence !== "") continue
    l = l.replace(/\s+\^[A-Za-z0-9-]+\s*$/, "")
    l = l.replace(/^(\s*(?:>\s*)+)\[!(\w+)\][+-]?\s*(.*)$/, function (m, q, kind, title) {
      return q + "**" + (title || kind.charAt(0).toUpperCase() + kind.slice(1)) + "**"
    })
    var code = [], cm, cre = /`[^`]*`/g
    while ((cm = cre.exec(l)) !== null) code.push([cm.index, cm.index + cm[0].length])
    var inCode = function (a, b) { return code.some(function (c) { return a < c[1] && b > c[0] }) }
    var subs = []
    var links = inLine(l)
    for (var k = 0; k < links.length; k++) {
      var lk = links[k], shown = l.substring(lk.inner[0], lk.inner[1])
      if (inCode(lk.at, lk.end)) continue
      if (lk.kind === "wiki") {
        // No alias: the note's name, and the heading after it.
        if (lk.inner[0] === lk.at + 2 && lk.inner[1] === lk.end - 2)
          shown = (lk.target + (lk.heading && lk.heading.charAt(0) !== "^" ? " › " + lk.heading : "")).replace(/^ › /, "")
        subs.push({ at: lk.at, end: lk.end, to: "[" + esc(shown) + "](" + href("wiki", lk.target, lk.heading) + ")" })
      } else if (lk.kind === "embed") {
        subs.push({ at: lk.at, end: lk.end, to: "*" + esc(lk.target || shown) + "*" })
      } else if (lk.kind === "md" && !lk.url) {
        subs.push({ at: lk.at, end: lk.end, to: "[" + esc(shown) + "](" + href("md", lk.target, lk.heading) + ")" })
      }
    }
    var cs = cites ? cites(l) : []
    for (var c = 0; c < cs.length; c++) {
      if (inCode(cs[c].at, cs[c].end)) continue
      subs.push({ at: cs[c].at, end: cs[c].end, to: "[" + esc(cs[c].text) + "](cite:" + encodeURIComponent(cs[c].key) + ")" })
    }
    subs.sort(function (a, b) { return b.at - a.at })
    var until = l.length + 1
    for (var s = 0; s < subs.length; s++) {
      if (subs[s].end > until) continue
      l = l.substring(0, subs[s].at) + subs[s].to + l.substring(subs[s].end)
      until = subs[s].at
    }
    lines[i] = l
  }
  return lines.join("\n")
}
// A link the note beside drew (readable), as followLink takes it: wiki:
// and md: a note's, a heading in it after #; cite: a key; else the web.
function readLink(link) {
  var m = /^(wiki|md|cite):(.*)$/.exec(String(link))
  if (!m) return { kind: "url", url: String(link), target: "", heading: "" }
  var s = decode(m[2])
  if (m[1] === "cite") return { kind: "cite", key: s, url: "", target: "", heading: "" }
  var h = s.indexOf("#")
  return { kind: m[1], target: h >= 0 ? s.substring(0, h) : s, heading: h >= 0 ? s.substring(h + 1) : "", url: "" }
}
