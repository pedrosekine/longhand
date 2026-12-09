import QtQuick
import QtTest
import "../plugin-page/Theme.js" as Theme

// Hyprland's active border, read from a theme's hyprland.lua in each of the
// ways Omarchy writes it (the stock themes and its template), for the focus
// frame to draw as the active window's border is drawn.
TestCase {
  name: "Theme"

  function test_a_gradient() {
    compare(Theme.activeBorder('local active_border_color = { colors = { "#D6C24A", "#EC9E3E", "#FF8D92" }, angle = 45 }\n'
                               + 'local inactive_border_color = "#38382F"\n'),
            "#D6C24A #EC9E3E #FF8D92 45deg")
    compare(Theme.activeBorder('local active_border_color = { colors = { "rgba(8a8588ee)", "rgba(e2dddcee)" }, angle = 45 }'),
            "rgba(8a8588ee) rgba(e2dddcee) 45deg")
  }

  function test_one_colour() {
    compare(Theme.activeBorder('local active_border_color = "rgb(dcd7ba)"\nlocal inactive_border_color = "rgba(595959aa)"\n'),
            "rgb(dcd7ba)")
  }

  function test_the_inactive_one_is_never_read() {
    compare(Theme.activeBorder('local inactive_border_color = "#38382F"\n'), "")
    compare(Theme.activeBorder(""), "")
  }

  // Secondary text reads a step above faint text and under the foreground,
  // whatever the theme's contrast (2026-11-20: both came out one grey).
  function test_dim_sits_between_faint_and_the_foreground() {
    compare(Theme.dimTarget(4.5, 12.3), 6.0)                     // a dark theme: capped
    compare(Theme.dimTarget(4.5, 21), 6.0)
    var soft = Theme.dimTarget(4.5, 6.7)                         // rose-pine: the middle
    verify(soft > 4.5 * 1.15 && soft < 6.7 / 1.15, "between the two, a clear step from each: " + soft)
    compare(Theme.dimTarget(4.5, 4.5), 4.5)                      // no room: the faint grey itself
    compare(Theme.dimTarget(4.5, 3.0), 4.5)
    verify(Math.abs(Theme.dimTarget(7.0, 21) - 8.4) < 1e-9)        // Increase Contrast: above the faint grey still
  }

  function test_written_over_lines() {
    compare(Theme.activeBorder('local active_border_color = {\n  colors = { "#111111",\n "#222222" },\n  angle = 90,\n}\nhl.config({})\n'),
            "#111111 #222222 90deg")
  }

  // Settings' colour editor (2026-12-09): a colour as hue, saturation and
  // lightness and back, each moved on its own.
  function test_a_colour_there_and_back() {
    var cs = ["#000000", "#ffffff", "#2e3440", "#88c0d0", "#bf616a", "#a3be8c", "#f2efe8", "#7aa2f7", "#123456"]
    for (var i = 0; i < cs.length; i++) compare(Theme.hexOf(Theme.hsl(cs[i])), cs[i], cs[i])
    var red = Theme.hsl("#ff0000")
    compare(Math.round(red[0]), 0); compare(Math.round(red[1]), 100); compare(Math.round(red[2]), 50)
    var blue = Theme.hsl("#0000ff")
    compare(Math.round(blue[0]), 240)
  }

  function test_moving_one_of_the_three() {
    var h = [350, 40, 50]
    compare(Theme.nudge(h, 0, 15)[0], 5, "the hue goes round")
    compare(Theme.nudge([3, 40, 50], 0, -10)[0], 353, "…both ways")
    compare(Theme.nudge(h, 1, 100)[1], 100, "saturation stops at its end")
    compare(Theme.nudge(h, 2, -100)[2], 0, "…and lightness")
    compare(Theme.nudge(h, 2, 1), [350, 40, 51], "only the one moved")
    // Down and up again comes back to the same colour.
    var c = Theme.hsl("#88c0d0"), down = c
    for (var k = 0; k < 30; k++) down = Theme.nudge(down, 2, -1)
    for (k = 0; k < 30; k++) down = Theme.nudge(down, 2, 1)
    compare(Theme.hexOf(down), Theme.hexOf([c[0], c[1], Math.round(c[2])]))
  }

  function test_a_typed_colour() {
    compare(Theme.cleanHex("#A1B2C3"), "#a1b2c3")
    compare(Theme.cleanHex("a1b2c3"), "#a1b2c3")
    compare(Theme.cleanHex(" #abc "), "#aabbcc")
    compare(Theme.cleanHex("#abcd"), "")
    compare(Theme.cleanHex("red"), "")
    compare(Theme.cleanHex(""), "")
  }

  // Every key the page draws with is in the editor, once, paper and ink first.
  function test_the_editor_lists_every_key() {
    var keys = Theme.roles.map(function (r) { return r.key })
    compare(keys.slice(0, 2), ["background", "foreground"])
    var want = ["accent", "dark_background", "dark_foreground", "muted", "light_foreground", "selection",
                "red", "yellow", "orange", "green", "blue", "magenta", "cyan"]
    for (var i = 0; i < want.length; i++) verify(keys.indexOf(want[i]) >= 0, want[i])
    compare(keys.length, 15)
    for (var j = 0; j < Theme.roles.length; j++) verify(Theme.roles[j].name !== "" && Theme.roles[j].what !== "", keys[j])
  }
}
