.pragma library

// The shell's buttons name their pictures by a Nerd Font's code points.
// Windows and macOS ship no Nerd Font by default: Windows has the same
// pictures in Segoe Fluent Icons / Segoe MDL2 Assets; macOS falls back to
// clean standard Unicode symbols in the system font.
var OWN = {
  "": "",   // play
  "": "",   // pause
  "": "",   // on to the next
  "": ""    // back to the start
}

// Each with U+FE0E, text presentation: without it CoreText may draw ▶ ⏸ ⏭
// from Apple Color Emoji, blue tiles among the card's grey text.
var UNICODE = {
  "": "▶\uFE0E",   // play
  "": "⏸\uFE0E",   // pause
  "": "⏭\uFE0E",   // on to the next
  "": "↻\uFE0E"    // back to the start
}

function face(families) {
  if (families.indexOf("Segoe Fluent Icons") >= 0) return "Segoe Fluent Icons"
  if (families.indexOf("Segoe MDL2 Assets") >= 0) return "Segoe MDL2 Assets"
  return ""
}

// What to draw for a picture and in which face: Windows' own when it has
// one, Unicode on macOS (no Nerd Font), else the text as it was given.
function drawn(iconText, families, fallbackFace) {
  var f = face(families)
  if (f !== "" && OWN[iconText] !== undefined) return { text: OWN[iconText], face: f }
  if (typeof Qt !== "undefined" && Qt.platform.os === "osx" && UNICODE[iconText] !== undefined)
    return { text: UNICODE[iconText], face: fallbackFace }
  return { text: iconText, face: fallbackFace }
}
