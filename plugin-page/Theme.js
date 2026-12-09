// What a theme's hyprland.lua says Hyprland's active border is, in the
// shell's own words for a border ("#D6C24A #EC9E3E #FF8D92 45deg"), for
// Border.resolvedGradient to read. Omarchy writes it one of two ways, as a
// colour or as a gradient:
//   local active_border_color = "rgb(dcd7ba)"
//   local active_border_color = { colors = { "rgba(8a8588ee)", "rgba(e2dddcee)" }, angle = 45 }
// Empty when the file says nothing (ThemeColors' activeBorder; the accent
// stands in).
.pragma library

function activeBorder(text) {
  var t = String(text || "")
  var at = t.search(/\bactive_border_color\s*=/)
  if (at < 0) return ""
  var rest = t.slice(at).replace(/^[^=]*=/, "")
  var end = rest.search(/\n\s*(local\s|hl\.)/)
  var def = end >= 0 ? rest.slice(0, end) : rest
  var colours = [], m, re = /"([^"]+)"/g
  while ((m = re.exec(def)) !== null) colours.push(m[1].replace(/\s+/g, ""))
  var angle = def.match(/angle\s*=\s*(-?\d+(?:\.\d+)?)/)
  return colours.length === 0 ? "" : colours.join(" ") + (angle ? " " + angle[1] + "deg" : "")
}

// How strongly the page's secondary text must read, as a contrast with the
// ground, given what its faint text is held to (`faint`, 4.5:1) and what the
// theme's own foreground reaches (`top`). The two greys are two steps of one
// ladder — a block the agent may answer reads dim, one it may not reads
// faint — so secondary text sits between the faint grey and the foreground:
// their middle as the eye counts it (a ratio's middle is its geometric
// mean), and no brighter than 6:1, where it would stop reading as secondary.
// On 2026-11-20 both were held to 4.5:1 and came out one colour. Faint held
// higher (7:1, Increase Contrast), the cap rises with it: never below faint.
function dimTarget(faint, top) {
  if (!(top > faint)) return faint
  return Math.min(Math.max(6.0, faint * 1.2), Math.sqrt(faint * top))
}

// Settings → Theme's own editor (2026-12-09, themes/README.md): a colour as
// three numbers a person can move one at a time with ←→ or a slider: its
// hue (0–360°), saturation and lightness (0–100%). The editor keeps the
// three while a colour is open and writes the hex from them, so walking
// the lightness down and up again comes back to the same hue, which a
// round trip through the hex at every step would not.
function hsl(hex) {
  var h = cleanHex(hex)
  if (h === "") return [0, 0, 0]
  var r = parseInt(h.substr(1, 2), 16) / 255, g = parseInt(h.substr(3, 2), 16) / 255, b = parseInt(h.substr(5, 2), 16) / 255
  var max = Math.max(r, g, b), min = Math.min(r, g, b), l = (max + min) / 2, d = max - min
  var hue = 0, s = 0
  if (d > 0) {
    s = d / (1 - Math.abs(2 * l - 1))
    if (max === r) hue = 60 * (((g - b) / d) % 6)
    else if (max === g) hue = 60 * ((b - r) / d + 2)
    else hue = 60 * ((r - g) / d + 4)
    if (hue < 0) hue += 360
  }
  return [hue, Math.min(100, s * 100), l * 100]
}

function hexOf(hsl3) {
  var h = ((hsl3[0] % 360) + 360) % 360, s = Math.max(0, Math.min(100, hsl3[1])) / 100, l = Math.max(0, Math.min(100, hsl3[2])) / 100
  var c = (1 - Math.abs(2 * l - 1)) * s, x = c * (1 - Math.abs((h / 60) % 2 - 1)), m = l - c / 2
  var rgb = h < 60 ? [c, x, 0] : h < 120 ? [x, c, 0] : h < 180 ? [0, c, x] : h < 240 ? [0, x, c] : h < 300 ? [x, 0, c] : [c, 0, x]
  return "#" + rgb.map(function (v) {
    var n = Math.round((v + m) * 255)
    return (n < 16 ? "0" : "") + Math.max(0, Math.min(255, n)).toString(16)
  }).join("")
}

// One of the three moved by `by`: the hue goes round, the others stop at
// their ends. `part` 0 hue, 1 saturation, 2 lightness.
function nudge(hsl3, part, by) {
  var out = [hsl3[0], hsl3[1], hsl3[2]]
  if (part === 0) out[0] = ((Math.round(out[0]) + by) % 360 + 360) % 360
  else out[part] = Math.max(0, Math.min(100, Math.round(out[part]) + by))
  return out
}

// What a person types or pastes for a colour, written the one way the
// files have it ("#a1b2c3"): with or without the #, three digits or six,
// any case. "" when it is not a colour.
function cleanHex(text) {
  var t = String(text || "").trim().replace(/^#/, "").toLowerCase()
  if (/^[0-9a-f]{3}$/.test(t)) t = t[0] + t[0] + t[1] + t[1] + t[2] + t[2]
  return /^[0-9a-f]{6}$/.test(t) ? "#" + t : ""
}

// The keys a theme's file holds, in the order a person would change them
// (paper and ink first), each in the page's words: what the editor lists.
// Omarchy's colors.toml names them so (themes/README.md, The files).
var roles = [
  { key: "background", name: "Paper", what: "the page itself" },
  { key: "foreground", name: "Ink", what: "the words" },
  { key: "accent", name: "Accent", what: "the first heading, bullets, what the pointer is over" },
  { key: "dark_background", name: "Sunk paper", what: "private notes, tips, code: a shade darker than the paper" },
  { key: "dark_foreground", name: "Faint words", what: "hints, what is at rest" },
  { key: "muted", name: "Faint, second choice", what: "the faint words, when the first does not read" },
  { key: "light_foreground", name: "Quiet words", what: "dates, done items: a step above faint" },
  { key: "selection", name: "Selection", what: "behind selected words" },
  { key: "red", name: "Late", what: "what is late" },
  { key: "yellow", name: "Search match", what: "under a match, faintly" },
  { key: "orange", name: "Current match", what: "under the match you are on" },
  { key: "green", name: "Tick", what: "a done box" },
  { key: "blue", name: "Links", what: "links" },
  { key: "magenta", name: "Private", what: "the lock on private things" },
  { key: "cyan", name: "Heading, spare", what: "the first heading's colour when the accent is a grey" }
]
