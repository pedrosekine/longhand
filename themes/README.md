# Themes

On Omarchy the page is drawn in Omarchy's theme by default, read from
`~/.local/state/omarchy/current/theme/colors.toml`, and changes when it does;
since 2026-12-05 any other theme can be kept for Longhand alone
([On Omarchy](#on-omarchy), below).
On macOS, Windows and other Linux desktops there is no such file: the host
(`windows/`) stands in for it, and since 2026-11-29 it says the colors.toml of
the theme picked in **Settings → Appearance → Theme** (`windows/themes.py`;
in General until 2026-12-05), in its light or its dark as the system's
appearance is, followed live.
Each theme is shown on the page as the list reaches it, and beside the list
a note is drawn in it (2026-12-01), in the page's mode or, after Tab, the
theme's other one, its roles worked out by the same `ThemeColors.qml`.

| Theme | Light | Dark | From |
| --- | --- | --- | --- |
| **Longhand** (the default) | paper | ink | Longhand's own |
| **System** | the system's | the system's | macOS's or Windows' colours and accent (`macos/palette.py`, `windows/palette.py`), as before themes |
| Catppuccin | Latte | Mocha | MIT |
| Rosé Pine | Dawn | Main | MIT |
| Gruvbox | light | dark | MIT |
| Tokyo Night | Light | Night | MIT |
| Everforest | light | dark | MIT |
| Kanagawa | Lotus | Wave | MIT |
| Nord | — | dark only | MIT |

Sources, licences and notices: [NOTICES.md](NOTICES.md).

## The files

Each theme is a folder, `light.toml` and `dark.toml` in it, or one of the two
for a theme that is only dark or only light (it is drawn so whatever the
system's appearance, and the list says so). Each is an Omarchy colors.toml:
the same keys, read by the same reader (`plugin-page/ThemeColors.qml`), so an
Omarchy theme's file could stand in for one as it is:

| Key | What the page does with it |
| --- | --- |
| `background`, `foreground` | the paper and the ink |
| `accent` | H1 (the heading ladder starts from it: H2 halfway to the ink), bullets, what the pointer is over, the seal when lit |
| `dark_background` | the sunk paper: private notes, tips, code. A shade darker than the paper |
| `dark_foreground`, `muted` | faint words (hints, what is at rest), the first of them that reads at 4.5:1 |
| `light_foreground` | secondary words (dates, done items), a step above faint |
| `selection` | behind selected words, opaque |
| `red` | what is late, the urgent colour |
| `yellow`, `orange` | a search match (30% under the words), the current one (55%) |
| `green` | a tick |
| `blue` | links |
| `magenta` | the lock on private things |
| `cyan` | a heading's colour where the accent has none to lend |
| `name` | the name in the list (not a colour; Omarchy's files have none, and the folder's name stands in) |

`tests/test_themes.py` holds every shipped theme, light and dark, to what the
page needs: the ink at 4.5:1 on both papers (Longhand's at 7:1), the
colours set as words at 4.5:1 as the file gives them, H1 plainly coloured and
not the colour of what is late, the words over a search match, the current
one and the selection at 4.5:1 with each still to be seen. Where an author's
colour did not reach that, the file says what it was, what it is and why
(`# Changed for the page`): moved along the line the page itself would move it
(`ThemeColors.toward`), or, for the search marks, the same hue made lighter or
darker until the words over it read.

## Longhand's own

The launcher's seal is cream on a charcoal tile (`#f2efe8` on `#26262b`,
`launcher/longhand.svg`). Longhand's theme is that icon as paper: in the light,
the cream is the paper and the charcoal the ink; in the dark, the tile is the
paper and the seal's cream the ink. So the page, the seal (in the accent when
lit) and the icon in the theme's colours (`tools/theme_icon.py`, the tray's)
are one thing. The accent is a rubric, the warm red-brown scribes set headings
in; red, for what is late, is a cooler crimson (a rose in the dark), so a late
deadline never reads as a heading.

## On Omarchy

Settings → Appearance → Theme (`plugin-page/page_themes.py`) lists, in order:

1. **Follow Omarchy**, the default: whatever `omarchy theme set` last set,
   the page changing with it, as it always has. The row names the theme set
   now, found by its colours.
2. **Longhand**, the house theme, light or dark as Omarchy's current theme is
   (`tools/install-plugins` copies `themes/longhand/` beside the page).
3. **Every Omarchy theme**: the person's (`~/.config/omarchy/themes`, marked
   "yours"), then the stock ones (`/usr/share/omarchy/themes`, and
   `~/.local/share/omarchy/themes` on older installs). A folder with no
   `colors.toml` (a theme from before Omarchy had one) is left out.
4. **Your own**, from `~/.config/longhand/themes/` as below.

Each is shown on the page as the list reaches it; Enter keeps it (`theme` in
settings.json), Esc goes back. One kept is the page's alone: the page reads
its file in place of Omarchy's current one and draws its paper, ink, fills
and focus frame from it (`ThemeColors.file`, `Page.qml`'s `background`,
`selectedFill`, …), while the desktop, the bar's widget and the launcher's
icon go on following Omarchy. A PDF export in "your theme" is in it too
(`longhand-agent export --colors`). Longhand's own palettes beyond the house
theme (Catppuccin, Gruvbox, …) are not listed on Omarchy, which ships its
own of each.

## Your own

A folder in `~/.config/longhand/themes/` (`$XDG_CONFIG_HOME/longhand/themes/`)
is in the list after the shipped ones: a `light.toml` and a `dark.toml`, or an
Omarchy theme's `colors.toml` as it is (light or dark by its paper). One named
as a shipped theme (`gruvbox/`) is used in its place. They are read when
Settings opens the list; nothing holds them to the page's contrast but you.

`Ctrl+E` on a theme in the list (or "make your own from this one" under it)
makes one (2026-12-05): its colours, in each mode it has, copied into a new
folder there (`tokyo-night-mine/`, never over one that is there), named
"Tokyo Night (mine)", each key the page draws with said what it does with
it, kept, and its file opened to edit. On Omarchy each save shows on the page
at once, since the page watches the file it is drawn from; off Omarchy, when
the theme is picked again. `Ctrl+E` on one of your own opens its file. An
editor of the colours in Settings itself is to come.

## What follows the theme

On the host, the shell's palette (`windows/shim/qs/Commons/Color.qml`) draws
with the theme, so everything drawn from it follows: the page and its sheets,
the chat pane, the window's title bar (`macos/cocoa.py`, `windows/dwm.py`
blend it into the paper), the timer's and the deadlines' popups, the tray's
icons and the seal in it, and the PDF export's theme look (`agent/export.py`).
A real colors.toml at Omarchy's path still wins over all of it, as it did over
the system's colours, and Settings says so.

The pick is `theme` in `settings.json`, which the Settings sheet writes; a
`"theme"` in `config.json`, set by hand, is read when settings.json has none.
No `theme` at all is Longhand's.
