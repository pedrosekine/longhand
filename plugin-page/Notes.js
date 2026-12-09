// A version's notes as the What's new card draws them (2026-11-29;
// WhatsNewSheet.qml): CHANGELOG.md's section for the version installed,
// or a release's notes on GitHub, Markdown either way. One entry a line:
// a heading, an item (its wrapped lines joined), or a paragraph, with
// Markdown's marks taken off; the card draws them in the page's own type,
// not Markdown's sizes.
.pragma library
.import "Shortcuts.js" as Sc

function plain(s) {
  return String(s)
    .replace(/!\[[^\]]*\]\([^)]*\)/g, "")              // a picture: nothing to draw it with
    .replace(/\[([^\]]+)\]\([^)]*\)/g, "$1")           // a link: its words
    .replace(/\*\*([^*]+)\*\*/g, "$1").replace(/__([^_]+)__/g, "$1")
    .replace(/(^|[\s(])\*([^*\s][^*]*)\*/g, "$1$2").replace(/(^|[\s(])_([^_\s][^_]*)_/g, "$1$2")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/<[^>]+>/g, "")
    .replace(/\s+/g, " ").trim()
}

function lines(md) {
  var out = []
  var cur = null
  String(md || "").split(/\r?\n/).forEach(function (raw) {
    var line = raw.replace(/\s+$/, "")
    if (/^\s*$/.test(line)) { cur = null; return }
    var h = /^#{1,6}\s+(.*)$/.exec(line)
    if (h) { out.push({ kind: "head", text: plain(h[1]) }); cur = null; return }
    var it = /^\s*[-*+]\s+(.*)$/.exec(line)
    if (it) { cur = { kind: "item", text: plain(it[1]) }; out.push(cur); return }
    if (cur) { cur.text = plain(cur.text + " " + line); return }
    cur = { kind: "text", text: plain(line) }
    out.push(cur)
  })
  return out.filter(function (l) { return l.text !== "" })
}

// When the last look was, in the page's words: "today", "yesterday",
// "3 days ago"; "" when never.
function looked(checked, now) {
  if (typeof checked !== "number" || !(checked > 0)) return ""
  var then = new Date(checked * 1000), at = new Date(now)
  var day = function (d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() }
  var days = Math.round((day(at) - day(then)) / 86400000)
  return days <= 0 ? "today" : days === 1 ? "yesterday" : days + " days ago"
}

// An item's words as the update card draws them (2026-12-05;
// tools/updates.py, outline): Text.StyledText, the keys in backticks
// (`Ctrl+E`) in `keyColor` so they stand out of the dim sentence, and
// nothing else of the text taken for markup. A key is written as Omarchy
// has it, and drawn as this person has it (Sc.keyHere: `Alt+A` is
// Cmd+Opt+A on a Mac; a key moved, the one they press now).
function styled(s, keyColor) {
  var esc = function (t) { return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
  return String(s || "").replace(/`([^`]+)`|[^`]+/g, function (m, k) {
    return k === undefined || k === "" ? esc(m) : "<font color=\"" + keyColor + "\">" + esc(Sc.keyHere(k)) + "</font>"
  })
}

// The same words with no marks at all: tips, the tests.
function bare(s) { return String(s || "").replace(/`([^`]+)`/g, function (m, k) { return Sc.keyHere(k) }) }

// A version's outline (tools/updates.py) split for the card: `highlights`,
// the items under a group named Highlights, and `rest`, every other group
// as rows to draw ({kind: "version" | "head" | "item", …}), a version's
// own heading first when there are several (a few versions behind).
function arrange(outlines) {
  var hl = [], rest = [], total = 0
  var list = outlines || []
  list.forEach(function (o) {
    total += o.count || 0
    if (list.length > 1) rest.push({ kind: "version", text: o.tag + (o.title ? "  ·  " + o.title : ""), lead: "" })
    ;(o.groups || []).forEach(function (g) {
      if (/^highlights?$/i.test(String(g.name))) {
        g.items.forEach(function (it) { hl.push({ kind: "item", lead: it.lead, text: it.text }) })
        return
      }
      if (g.name !== "") rest.push({ kind: "head", text: g.name, lead: "" })
      g.items.forEach(function (it) { rest.push({ kind: "item", lead: it.lead, text: it.text }) })
    })
  })
  return { highlights: hl, rest: rest, total: total }
}
