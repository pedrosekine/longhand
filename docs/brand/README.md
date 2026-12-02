# Longhand logo — source of truth

**Use the A2 seal. The active asset is its “Open cuts” refinement.**
For logo placement, exports, and theme integration, start with the assets below.
The files under `explorations/` are historical references.

![Current launcher logo](../../launcher/longhand.svg)

## STATUS — 17 October 2026

| Decision | Status |
| --- | --- |
| Chosen design | **A2**, explicitly chosen by Pedro in round two |
| Active refinement | **Open cuts**, selected by the agent for the authorised launcher trial; further optical tuning remains possible |
| Canonical identity | `a2-open-cuts`; use the current assets below for new work |
| Launcher | Since 2026-10-18 in the theme's colours: `tools/theme_icon.py` writes a copy of `launcher/longhand.svg` (tile = theme background, seal = accent, moved towards the foreground until it reads at 3:1) to `~/.local/state/longhand/icon/longhand-<hash>.svg`, and the desktop entry (written from `launcher/longhand.desktop`) points `Icon=` at it; an Omarchy `theme-set` hook runs it on every theme change. The hicolor symlink to the canonical file stays for anything that looks the name up |
| Page header | **Placed 2026-10-17**: the seal hung before the date and opened the sidebar. **Moved 2026-10-21** (Pedro's call, the day-conversation grilling): the seal sits at the header's centre and opens or closes the day conversation in the right pane; the date, at the left, opens the left sidebar — the click lands on the side the thing appears. **Changed 2026-12-02** (Pedro's call): each pane has its own door, a small window at its end of the header, and the seal moves between home and the dashboard — over the note it opens the dashboard; on the dashboard it stands in the same place, the centre of the top line, lit in the dim grey, and takes you back; it turns a fifth of a turn as the page changes under it. (Placed at the head of the dashboard's line for an hour the same day: it left the centre, outweighed the title and was dropped.) Still drawn from the master path by `plugin-page/LogoMark.qml`, still never a badge |
| Other product placements | The first run's sheet (2026-11-29): the seal, small and faint, over "Welcome to Longhand", identifying Longhand itself; the header's is hidden meanwhile. Planned: the seal as the "made together" mark on boxes and bullets (`docs/agent.md`), an experiment; nothing in the bar or agent UI yet |
| Theme adaptation | In the page, yes: the seal takes the theme's colours (faint, the accent on hover, the foreground while the sidebar is open). On the launcher, yes since 2026-10-18 (above); checked rendered in four themes, the live launcher after a real theme change still to be looked at |
| Verification | SVGs rendered at 16, 24, 32, 48, 64, and 256 px; installed bytes match. Rechecked 2026-10-17 at 16–64 px on dark and light: clear from 24 px; at 16 px the five cuts nearly close into a plain flower. The live launcher itself is still unseen |

The user chose the design; the agent selected its small refinement for trial.
Original A2 is an approved historical ancestor, not a second active logo.

## Assets to use

| Resource | Use |
| --- | --- |
| [Canonical mark](../../launcher/longhand-mark.svg) | Transparent, single-colour vector; authoritative silhouette for new placements and colour variants |
| [Launcher icon](../../launcher/longhand.svg) | Same silhouette, cream on a charcoal tile; current desktop asset |
| [Desktop entry](../../launcher/longhand.desktop) | Launcher integration; resolves the `longhand` icon name |
| [Desktop entry, other Linux desktops](../../launcher/longhand-qt.desktop) | The same, for the PySide6 host off Omarchy (2026-11-29); the same `longhand` icon name, linked into hicolor by `longhand install` (windows/linux_desktop.py) |
| [Historical comparison](explorations/round-three/comparison.png) | Explains the finishing decision; contains alternatives and is not an export source |

Both canonical SVG roots identify themselves with `data-longhand-logo="a2-open-cuts"`
and `data-longhand-status="canonical"`. Historical SVGs carry
`data-longhand-status="historical-reference"` instead.

Reuse the master's path for derivatives. The launcher contains that same path
with a scale/translation and a separate rounded-square tile. The tile is a
presentation treatment, not part of the seal. Proof images and historical
generators are not sources for current product exports.

## Identity and placement

A minimal maker's signature for a personal writing tool: five broad lobes,
five short rounded recesses, upright and symmetrical. The Montblanc reference
inspired the writing-instrument association and restraint, not a source asset.
The five parts have no assigned symbolic meaning.

Keep the contour, orientation, and proportions consistent. Scale uniformly and
retain breathing room. Colour and surrounding surface can follow the context.
The serif lettering in proof sheets was contextual; no brand typeface or
wordmark has been selected.

Use the seal to identify Longhand itself, and — since 2026-10-17, as an
experiment the student chose — what a person and Longhand's agent made
**together**. It should not become an agent-reply, notification, urgency, or
task-status indicator. Repeated product placements are intended; their exact
locations remain open.

**Planned (2026-10-17, `docs/agent.md` → "Who made it"):** each box and
bullet the agent touched will be drawn by who made it — the person's as
today, the agent's as a hollow ◇, and a line made together as the seal,
small, in place of the box or the dot, in the theme's colour. "Together" is
read as identity, not status: it says what Longhand is (a person and an agent
writing in one hand), so it narrows the rule above rather than breaking it.
If it reads as a status in use, the fallback is ◈. Not built yet.

**In the page (2026-10-17):** the seal hangs in the margin before the
header's date, so the date stays in line with the writing, at about the
date's height. It is the visible door to the sidebar — where the calendar,
projects, keys and settings live, kept out of the main pane — and clicking it
opens or closes the sidebar, nothing else; "back to today" beside the date is
the way to today. It is drawn from the master's path (`LogoMark.qml`,
multisampled; `tests/test_brand.py` fails if the path drifts) and coloured
by the page from the Omarchy theme. Clicks are counted as `seal` in the
usage log, so the stats can say whether the mark is found.

**Moved (2026-10-21):** the seal now sits at the centre of the header and
is the door to the **day conversation** in the right pane (`docs/agent.md`):
the place where the person and Longhand's agent talk — identity, still,
"a person and an agent writing in one hand". It opens and closes it,
nothing else, and never carries a badge, even when the morning's
observation waits there. (The header's "agent" word was meant to say
that; it never did, and since 2026-11-26 the header says only that a
block's reply waits, "a reply".) The sidebar's
door is the date, at the left, so a click lands on the side where the thing
appears.

**Changed (2026-12-02):** the panes got doors of their own, a small window
at each end of the header (`PaneIcon.qml`), and the seal became the way
between **home and the dashboard**: over the note, a click opens the
dashboard; on the dashboard the seal stands in exactly the same place, on
the window's centre in the top line, lit in the dim grey (faint over the
note), and a click goes back to the note (`Ctrl+2` in the middle does the
same). When the middle changes the seal turns a fifth of a turn, one lobe,
so it ends in its own shape: the page turns under a mark that stays. For
this the dashboard's head took the note's two lines — the frame (doors,
name, seal, the agent's ◇) above, its tools (views, ⌕, courses) below.
Tried first at the head of the dashboard's line, after the sidebar's door:
it left Longhand's one fixed point and outweighed the title. Still
identity, not status: it says where Longhand's two places are, and never
carries a badge.

## Colour and theme adaptation

**Current:** the master uses `currentColor`; the launcher has explicit fills
`#f2efe8` (mark) and `#26262b` (tile). SVG format alone does not make an icon
theme-aware. A separately loaded SVG does not inherit its host's CSS colour;
QML also needs an explicit rendering/tinting approach. Supply a concrete fill
or render the vector through the product's colour mechanism.

**Implemented for the launcher (2026-10-18), `tools/theme_icon.py`:** the
logo colour is derived from the Omarchy accent. Check contrast against the actual surface, adjust lightness
when necessary, and fall back to the theme's foreground. Neutral themes may
intentionally yield a neutral mark. Window-frame highlights and the palette
accent are different roles; do not assume they are interchangeable.

Longhand watches the palette in [ThemeColors.qml](../../plugin-page/ThemeColors.qml).
In the installed Omarchy version, palettes live under
`~/.local/state/omarchy/current/theme/`, and changes invoke the user `theme-set`
hook (`python3 tools/theme_icon.py --install-hook` installs ours). The
launcher draws app icons through an image cache keyed by the file's path
(`AppLibrary.iconSource`), so the generated icon's name carries a hash of
its colours: a theme change is a new path, never a stale cached image.
Over every stock theme the seal reads at 3.1:1 or better (rose-pine is the
lowest); on its own theme's surface the tile disappears and the seal stands
alone, which the rules above allow (the surface follows the context). Keep generated theme colours in user runtime state and canonical
geometry in the repo. Test live theme changes, light/dark surfaces, and caching
before describing adaptation as complete. Recheck installed Omarchy interfaces
when implementing it.

## Export and verification

Use canonical SVGs directly where supported. Raster images are derivatives,
never replacement masters. For example, from the repo root:

```bash
rsvg-convert launcher/longhand.svg -w 256 -h 256 -o /tmp/longhand-icon.png
```

For the transparent mark, supply an explicit colour through the renderer or
SVG fill. Preview it against its intended background. After rendering changes,
compare the silhouette with the master and inspect 16, 24, 32, and 48 px on
light/dark surfaces. Check contrast against the actual surface. For desktop
integration, verify the resolved icon file and live refresh behaviour.

## History and future decisions

[The exploration index](explorations/README.md) records each study's disposition.
Proof sheets, historical SVG snapshots, and the former page icon are reference
material. Generators there rebuild studies only; they do not publish a logo.

Update this document and the canonical assets together when a later decision
changes the active logo. Record durable user decisions in the vault's Longhand
project record as required by the working-environment rules.
