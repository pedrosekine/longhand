import QtQuick
import QtTest
import "../plugin-page/Faces.js" as Faces

// One row a family in Settings' font lists, "System" first (Faces.js, 2026-12-05).
TestCase {
  name: "Faces"

  // As Qt lists them: on Omarchy, on Windows, on any Linux with Noto.
  property var faces: ["Adwaita Mono", "Adwaita Sans",
    "CaskaydiaMono NF", "CaskaydiaMono NFM", "CaskaydiaMono NFP",
    "CaskaydiaMono Nerd Font", "CaskaydiaMono Nerd Font Mono", "CaskaydiaMono Nerd Font Propo",
    "Cascadia Code", "Cascadia Code NF", "Cascadia Code NF SemiBold", "Cascadia Mono",
    "Inter", "Inter 18pt", "Inter Display", "Liberation Sans", "Liberation Sans Narrow",
    "Noto Kufi Arabic", "Noto Sans", "Noto Sans Arabic", "Noto Sans CJK JP", "Noto Sans Mono", "Noto Sans Mono CJK SC",
    "Noto Serif", "Noto Serif Display", "Playfair Display",
    "Segoe UI", "Segoe UI Black", "Segoe UI Light", "Segoe UI Semibold", "Segoe UI Semilight",
    "Segoe UI Variable Display", "Segoe UI Variable Small", "Segoe UI Variable Text",
    "Bahnschrift", "Bahnschrift SemiBold SemiConden", "Source Code Pro", "Fira Sans", "Fira Sans Extra Condensed"]

  function names(list) { return list.map(function (r) { return r.label }) }

  function test_a_family_is_one_row() {
    var f = Faces.families(faces)
    compare(f.map(function (g) { return g.name }), ["Adwaita Mono", "Adwaita Sans", "CaskaydiaMono Nerd Font",
      "Cascadia Code", "Cascadia Code Nerd Font", "Cascadia Mono", "Inter", "Liberation Sans",
      "Noto Kufi Arabic", "Noto Sans", "Noto Sans Mono", "Noto Serif", "Playfair Display",
      "Segoe UI", "Segoe UI Variable", "Bahnschrift", "Source Code Pro", "Fira Sans"])
    var cask = f[2]
    compare(cask.face, "CaskaydiaMono Nerd Font")          // the family's own name, not NF or Mono
    compare(cask.members.length, 6)
    compare(f[4].face, "Cascadia Code NF")                // none is called the family: the plainest
    compare(f[14].face, "Segoe UI Variable Text")         // the Text cut, before Display and Small
  }

  function test_a_name_is_not_cut_short() {
    compare(Faces.familyOf("Segoe UI"), "Segoe UI")       // "UI" is no script
    compare(Faces.familyOf("Source Code Pro"), "Source Code Pro")
    compare(Faces.familyOf("Black"), "Black")             // never the whole name
    compare(Faces.familyOf("JetBrains Mono ExtraBold"), "JetBrains Mono")
    compare(Faces.familyOf("Roboto Extra Light"), "Roboto")
    compare(Faces.familyOf("IBM Plex Sans Arabic"), "IBM Plex Sans")
  }

  function test_system_then_the_page_s_own_first() {
    var r = Faces.rows(faces, {})
    compare(r[0].face, Faces.SYSTEM)
    compare(r[0].label, "System")
    compare(r[1].face, "")
    compare(r[1].label, "The page's own")
    // The code font's own is the system's monospace: one row for both.
    var c = Faces.rows(faces, { own: false, mono: /mono|code/i })
    compare(c[1].label, "Adwaita Mono")
    verify(names(c).indexOf("The page's own") < 0)
  }

  function test_monospaced_families_first_for_code() {
    var c = names(Faces.rows(faces, { own: false, mono: /mono|code/i }))
    verify(c.indexOf("CaskaydiaMono Nerd Font") < c.indexOf("Adwaita Sans"))
    verify(c.indexOf("Noto Sans Mono") < c.indexOf("Inter"))
  }

  function test_a_variant_is_found_by_its_own_word() {
    compare(names(Faces.rows(faces, { query: "propo" })), ["CaskaydiaMono Nerd Font Propo"])
    compare(names(Faces.rows(faces, { query: "caskaydia" })), ["CaskaydiaMono Nerd Font"])
    compare(names(Faces.rows(faces, { query: "segoe semibold" })), ["Segoe UI Semibold"])
    compare(names(Faces.rows(faces, { query: "syst" })), ["System"])
    compare(Faces.rows(faces, { query: "caskaydia" })[0].more, 5)
  }

  function test_the_variant_in_use_is_kept() {
    var r = Faces.rows(faces, { inUse: "CaskaydiaMono NFM" })
    var i = Faces.indexOf(r, "CaskaydiaMono NFM")
    compare(r[i].label, "CaskaydiaMono NFM")               // a row of its own, where the list opens
    compare(r[i].face, "CaskaydiaMono NFM")               // Enter on the row changes nothing
    compare(r[i - 1].label, "CaskaydiaMono Nerd Font")     // its family's just above it…
    compare(r[i - 1].face, "CaskaydiaMono Nerd Font")      // …which takes the family's own face
    compare(Faces.indexOf(r, Faces.SYSTEM), 0)
    compare(Faces.indexOf(r, ""), 1)
    compare(Faces.indexOf(r, "Not Installed"), -1)
  }

  // A variant in use never hides its family's own face (2026-12-09: with
  // "Segoe UI Light" in use, "Segoe UI" could not be had, even by name).
  function test_the_family_s_own_face_is_still_there() {
    var r = Faces.rows(faces, { inUse: "Segoe UI Light", query: "segoe ui" })
    var faces_ = r.map(function (x) { return x.face })
    verify(faces_.indexOf("Segoe UI") >= 0)
    verify(faces_.indexOf("Segoe UI Light") >= 0)
    var d = Faces.rows(faces, { inUse: "Inter Display" })
    verify(d.map(function (x) { return x.face }).indexOf("Inter") >= 0)
    compare(d[Faces.indexOf(d, "Inter Display")].face, "Inter Display")
    // Grouped once, the rows the same.
    compare(names(Faces.rowsOf(Faces.families(faces), { query: "segoe" })), names(Faces.rows(faces, { query: "segoe" })))
  }
}
