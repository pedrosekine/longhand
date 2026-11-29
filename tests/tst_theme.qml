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
}
