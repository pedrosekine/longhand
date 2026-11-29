// A version's notes as the What's new card draws them (2026-11-29;
// WhatsNewSheet.qml): CHANGELOG.md's section for the version installed,
// or a release's notes on GitHub, Markdown either way. One entry a line:
// a heading, an item (its wrapped lines joined), or a paragraph, with
// Markdown's marks taken off; the card draws them in the page's own type,
// not Markdown's sizes.
.pragma library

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
