# Navigation: where the keys are, and how they move

_Decided 2026-10-23. The keys themselves are in [keys.md](keys.md), generated
from `plugin-page/Shortcuts.js`; the code is "panes" in `plugin-page/Page.qml`._

Before this, every pane decided on its own where the keys went when it
closed (almost always the note, even when the note was hidden behind the
dashboard), Esc meant something different in each place, Alt+→ opened the
margin in the note but moved focus in the sidebar, and nothing on screen
said which pane had the keyboard. This is the model that replaces it,
borrowed from how Hyprland and Omarchy treat windows.

## Three panes

The page is at most three panes side by side:

| Pane | What it shows | Its key |
|---|---|---|
| **left**: the sidebar | its space: Time (the calendar, the day's deadlines, the projects) or Files ([files.md](files.md)) | `Ctrl+1` |
| **center**: the middle | the note, or in its place the dashboard, the keys or settings | `Ctrl+2` |
| **right**: the agent's pane | the day's chat (its home), a block's chat beside the note, a task's beside the dashboard | `Ctrl+3` |

The digits since 2026-10-27 ([keys-proposal.md](keys-proposal.md)); the
brackets `Ctrl+[` `Ctrl+\` `Ctrl+]` before, which need AltGr on many
layouts.

The keyboard is always in exactly one pane. When it is in a side pane, the
**focus frame** (Omarchy's active border: the theme's own gradient for it,
read from its `hyprland.lua`, or its accent when it gives none) is drawn on
that pane's own edges, over its hairline. Each side pane
has its own, as each window has its border in Hyprland: when the keys move,
the one they leave fades out while the one they come to fades in, at
Hyprland's own pace (Omarchy's `border` animation, about half a second,
easing out). Nothing travels across the note (until 2026-10-25 one frame
slid from pane to pane). The middle never gets a frame
(2026-10-24): there the note's blinking cursor, or the dashboard's lit row,
already says where the keys are. So no frame on screen means the keys are in
the middle. Only the pane with the keys draws its selection (the row, the day, the
card), so one place is lit at a time; the one exception is the dashboard row
being talked about beside it, which stays faintly marked.

**Selecting never moves anything** (2026-11-13). Lighting a row, a day or a
card changes its fill and may show a key beside it, but never its size nor
the size or place of anything around it: what a row shows is decided by what
it holds, not by whether the keys are on it. So a key a selection offers is
drawn outside the row (the dashboard's chat key stands in the left gutter),
and a line a row has, such as its chat's last word, is there whether or not
it is selected. Keys named while Ctrl is held float over the rows for the same
reason.

## Moving

- **A pane's number** takes you to it, opening it if it is closed. Pressed
  while you are in a side pane, it closes it (2026-12-05, the student's:
  the key that opened it closes it). In the middle it switches between the
  note and the dashboard (a keys or settings sheet in its place closes
  instead). A side pane opened by its number opens as it was left: the
  sidebar on its space, the agent's pane on the day's chat.
- **`Ctrl+Alt+1` / `Ctrl+Alt+3`** switch what a side pane shows, opening it
  if need be: the sidebar between Time and Files, the agent's pane between
  the day's chat and the chat of what the middle has selected (the cursor's
  block beside the note, the row beside the dashboard, the paper). Until
  2026-12-05 the number pressed in the pane did this, as `Ctrl+Alt+2` is
  the middle's dashboard.
- **`Ctrl+Alt+2`** goes straight to the dashboard from anywhere, closing a
  keys or settings sheet over the middle; pressed on the dashboard it stays,
  so it never needs a look first (2026-10-30, Craft's modifier-and-digit
  views; `Ctrl+T` stays free for tabs).
- **`Ctrl+\`** opens or closes the sidebar and **`Ctrl+|`** (Ctrl+Shift+\)
  the agent's pane, wherever the keys are: Notion's and Craft's key for the
  sidebar, and its Shift for the other side, as VS Code pairs its two.
  Hovering over a pane's door (the small window at each end of the
  header) names both of its keys. The seal at the header's centre is home
  ↔ the dashboard, as `Ctrl+2` is in the middle; on the dashboard it
  stands in the same place, lit, the way back, and turns one lobe as the
  page changes (2026-12-02). The dashboard's head has the note's two
  lines: the frame above (doors, name, seal, ◇), its views, ⌕ and courses
  below, on one baseline.
- **`Alt+←` / `Alt+→`** move to the next open pane that way, as Super+arrows
  move between Hyprland's windows. They never close anything, and open one
  thing only: `Alt+→` in the note with nothing to its right opens the
  block's own conversation, without sending anything, as it did before the
  panes (brought back 2026-10-25: it was missed). Anywhere else, at the
  edge a hint says which key would open a pane there.
- **A click** in a pane puts the keys there too — on anything that acts in
  it as well, since 2026-11-25 (the mouse pass): the calendar's arrows, a
  project's fold, the dashboard's box and its bands, a PDF's page, a card's
  accept or undo. A click on the sheet's margins puts them into whatever
  the middle shows, never into a note hidden under a PDF or the export.
- `Ctrl+T`, `Ctrl+J`, `Ctrl+Shift+B` and `Ctrl+{`/`Ctrl+}` went with the
  brackets on 2026-10-27: the digits and the two toggles say it all.

Moving between panes never closes one. What replaces what is fixed: the
middle shows one thing at a time (the note, the dashboard, keys or settings),
and the agent's pane shows one room at a time. A block's conversation belongs
to the note, and a task's belongs to the dashboard, so each comes back when
its view does. The day's conversation goes with either. The sidebar is
independent of both.

**When the middle moves to something else** (a paper, a note, a day, back
or on; the student's rule, 2026-11-22), the agent's pane:

- **never opens by itself:** closed, it stays closed;
- **open, follows the middle:** a paper gets the paper's chat, a note from
  Files the note's, a day the day's chat;
- **has the day's chat beside what the agent may not be given:** a private
  PDF or note, a PDF with no words; never a chat of its own;
- **stays where it is while its box holds words not sent:** nothing is
  switched under the hand. A paper's or note's chat stays that paper's or
  note's until the middle comes back to it or moves again with the box
  empty;
- **changes nothing when the middle goes where it already is** (`Ctrl+[`
  back to the paper on screen, a link to it).

Following never takes the keys: they go where the move puts them (the
middle, for a link, a day or back), and stay in the pane only when it turns
with them in it. Before,
opening a paper or a file closed the pane, even the day's chat, so `Ctrl+[`
typed in a paper's chat could close it.

## Where the panes sit

One rule for both sides, both shapes and everything that can stand in the
middle (`plugin-page/Layout.js`, 2026-11-25): the side panes stand
**against the window's edges**, the sidebar at the left and the agent's pane
at the right, like an app's sidebars, so there is no dead strip outside
them. The overlay keeps its usual margin from the screen's edge. What is in
the middle is **centred in the room the panes leave** between them:

- **the note and a paper:** their own width (the measure, or a paper's
  wider column), centred in that room. A pane opening slides them by half
  its width (at the focus frame's pace), so the space either side of the
  note stays even. Only a room narrower than the note narrows it. While the
  agent's pane's edge is dragged, the note follows it without the slide;
- **the dashboard:** takes the room after the sidebar and, while a talk or
  the day's chat is beside it, after that pane too. Its list is centred in
  what is left;
- **keys:** takes the room after the sidebar (the agent's pane is hidden
  while it is open), its column centred in it;
- **settings:** the whole window (2026-11-30): the sidebar and the agent's
  pane step aside while it is open and are back as they were after; Ctrl+1
  closes it onto the sidebar. Its rail of sections and the section's rows
  are centred together.

In the window shape, a hairline marks each pane's inner edge.

Before 2026-11-25 the note was centred in the **window** and did not move
when a pane opened while it still fitted (2026-10-24). The dashboard and the
lists were already centred in the room, so the note was the one thing that
did not follow the rule. With the agent's pane open on a wide screen, the
note sat close against the chat with a wide empty strip on its other side.
It looked off-centre, and the eye had to cross the empty strip to read
(the student, 2026-11-25). Before 2026-10-24 the window recentred the note
in the room the sidebar left, so the sidebar pushed the note and the right
pane did not, and the overlay shrank the right pane instead. For a few hours
after that the panes hugged the note's edges, which left dead space between
each pane and the window's edge on a wide screen.

### The agent's pane, sized by hand (2026-11-22)

Designed with the student in a grilling (`docs/explorations/chat-width/`,
its README holds every decision and the benchmark). The pane's width is no
longer only what the note leaves:

- **Three ways, all kept.** Drag its edge (it lights, the pointer turns, a
  label gives the width while dragging; a double click puts the split back
  where it starts). **Alt+Shift+← / →** nudge it about 100 px, as Omarchy's
  Super+−/= do a window. **Alt+Z** flips between two remembered splits:
  *reading* (the middle wide; at first today's width) and *discussing* (the
  chat wide; at first the middle at its least). A drag or a nudge moves the
  split you are in. Nothing changes place: only the edge moves.
- **The middle's least.** A paper is never narrowed by a key past the
  column where its body text is still about 11 px (`Layout.paperFloor`,
  from the words' usual height that `longhand-read` gives with the span);
  a drag may go under it, down to 360 px, and the hint says the text is
  small. A note's least is today's 340 px: prose rewraps.
- **The chat's most** is what it can use: its measure (580 px) and, beside
  a paper, the rail of quoted words. Past it the room stays with the
  middle; answers never run wider than the measure.
- **One at a time.** When the middle's least and the pane's 300 px do not
  fit side by side (a narrow window), the chat shows over the middle while
  the keys are in it, the middle with the chat's strip at the right edge
  otherwise. Alt+← / Ctrl+3 go between them; Alt+Z has no split there and
  says so. (The carousel of 2026-12-06 stood here for a day; see below.)
- **Kept per screen width** (`pane-widths.json` in the state folder), and
  beside a paper apart from beside a note, so the laptop and the big screen
  each keep their own. The sidebar's right edge is dragged the same way
  since 2026-12-09 (`sidebar` there; a project's sections still widen it
  to 320 where there is room), a double click giving its widths back.
- **One at a time, the split's word** goes to the middle when clicked, as
  its tip says (2026-12-09): Alt+Z there only says the way.
- **Seen in the header:** the mode drawn and its word, an open book and
  *reading* or two speech bubbles and *discussing* (2026-12-02; until then a
  small window with the chat's share filled, which looked like the agent's
  door in the top line). Pointing at it draws a dashed line where the other
  split would put the edge, the part that would change hands lightly
  tinted; a click flips, hovering names the three ways, the hint under the
  box names Alt+Z. Beside the dashboard the pane keeps its own width.

### Tabs, always (2026-12-07)

The laptop's layout went through two days of tries in the real app: two
at a time, the chat as a drawer over the paper, the paper with its marks,
a carousel after Omarchy's scrolling layout (Pedro: "I love the
carousel"), then tabs when the chat is open (Pedro: "something like a tab
system whenever I want to have the chat open"). A review of the whole
before merging (2026-12-07) found one situation laid out three ways, the
middle rearranged by Ctrl+3; Pedro: "go for your recommendation", tabs
always:

- **Every sheet beside the note is a tab**, the note's the first (a paper
  from a citation, a note from a link). A second paper adds a tab and
  shows it; one already open is shown again at its page.
- **Side by side or one pane** is decided as if the chat were open
  (`Page.tabsOn`): where the note, the sheet and the chat fit at reading
  widths (a note 520 px, a paper 600 px) the note and the sheet stand side
  by side under their tabs (a big screen); where they do not (the laptop)
  they share one pane and one tab is shown. So opening or closing the chat
  never moves the middle; only the window's width or the sidebar does.
- **Side by side, the edge between them** drags (lit under the hand, as
  the chat's): the note takes what the hand leaves, kept per screen width
  (`pane-widths.json`, `beside`); a double click gives the widths back.
- **Moving.** Alt+→ goes note → each sheet → chat; Alt+← from the chat goes
  back into the tab shown, which stays shown while the keys are in the
  chat. A click on a tab shows it, the keys with it Ctrl+Tab and
  Ctrl+Shift+Tab (2026-12-07, Pedro) go to the next tab and the one
  before, round, the keys in it, from anywhere; on a Mac Control+Tab, as
  Safari has it (Cmd+Tab is the system's).
- **Leaving and closing** (the review: Esc closed a tab, and Back could not
  bring it back). Esc in a sheet beside goes back to the note: out one
  level, the sheet kept as its tab. Ctrl+W (Cmd+Shift+W on a Mac, where
  Cmd+W puts the page away), the tab's × or a middle click closes it.
  Closing is a step in Back's history: Ctrl+[ opens the tab again at its
  page, the keys in it.
- **Names.** The tab names the sheet; the sheet's head says only where it
  is in it (p. 3 of 6), or, on a note, how to write in it (below). What the page says in passing
  stands at the tab bar's right end, quietly, never in the date's place.
- **The chat follows the sheet** (Pedro: "make the chat change modes"):
  in a paper's tab, or side by side in the paper the keys were last in,
  that paper's own chat (`note --file` on its PDF, as the paper in the
  middle has); in the note's, the one chat. Its head says whose (CHAT ·
  THE DAY, CHAT · MOSER ET AL. 2023). Each chat keeps what was being
  written in it, whichever way the chat changes (`chatDrafts`, keyed by
  the room: a question typed in a paper's chat once showed in the day's
  after Ctrl+|). A chat chosen otherwise (a note from Files) is left as it
  is.
- **Your marks on a paper's tab** (2026-12-06, Pedro's pick of three:
  "Marks list in the paper's chat"): the paper's chat opens on its marks,
  as the paper in the middle always has (MARKS · MOSER ET AL. 2023): each
  highlight with its note, each question with its answer or "waiting".
  ↑/↓ show the mark in the paper beside, Enter asks about it, Tab is the
  chat, Esc in the chat the marks; words left in the paper's box open it
  on the chat instead; where it was left in each paper is kept. Enter on a
  mark in the paper itself goes to the same chat, the mark attached.
  `Paper.qml` `item`/`rel` are the paper the room is about, in the middle
  or beside. Not chosen: the reading note as a tab, dots in the margin.
- **In a tab, from anywhere** (2026-12-07, Pedro, of a project in the
  sidebar: "there is no way to open in a different tab … an entire
  experience considering that"). One rule for every list and link:
  Enter or a click opens it here, in the note's place (Back returns);
  **Alt+Enter, Ctrl+click or a middle click opens it in a tab**, the note
  kept. That holds on a project's rows (a section opens its day, a paper
  or a question the paper), the calendar's days, Read today, Files,
  Ctrl+O's notes, days and hits, a chat's sources, and links in the note.
  In the note Alt+Enter on a link shows its card first (1A); Alt+Enter
  again, or Shift+Enter in the card, is the tab, a note's link as a
  paper's; Enter in the card still opens a note here. What the note's own
  tab shows is shown there, never opened twice; a day not written yet
  opens only here (Enter starts it). The first few times a row opens
  here, once Back's own hints are said, the page names the tab key, until
  one tab has been opened so; the sidebar's foot lists it.
- **Every tab is written in.** A note's tab shows it to read; Enter in it,
  or a double click, swaps it with the note (`besideWrite`): it goes into
  the editor, and what the note's tab had (a note, a day, a paper) takes
  its tab where it was. No step in Back's history (both stay open); Enter
  in that tab swaps them back. One editor, so the first tab is where
  writing happens, and any tab can become it. To read, a note's tab draws
  it as it reads (2026-12-09, `Links.readable`): no front matter or
  `^ids`, its links and citations drawn as links, followed when clicked
  (a note to its tab or here, a heading of its own, a citation's paper),
  its words selected with the mouse and copied with Ctrl+C.
- **The carousel is gone**: a narrow window is one at a time (above).
  Not built: a two-finger swipe between tabs; tabs sliding in.

### Citations: one piece, edited on purpose (2026-12-07)

A citation reads as the paper will print it, "(Moser et al. 2023)", and
is one piece to the arrows, Backspace and Delete. To change it (a page),
F2 at it, Alt+click on it, or "edit" in its card writes it out with the
cursor before its `]`; once the cursor leaves it, it is drawn again. The
mouse's tip on it: the paper, then "in a tab (Ctrl+click)" and "its card
(click) · edit it (Alt+click, F2)" with their keys.

## Esc: let go, then close

Esc lets go of what is passing, then closes the pane you are in. A side
pane never takes more than two (2026-12-05). In order:

1. something passing ends: find, "when?", an `@` list, a selection in the
   note, letters typed to find a project, the files' filter, an answer
   being written (it stops), a card picked in the agent's pane, a settings
   sub-view back to settings;
2. in a paper's chat, the paper's marks (the room's list); in a sheet
   beside the note, the note (the sheet stays as its tab: closing a tab
   is Ctrl+W or its ×, never Esc);
3. otherwise the pane you are in closes: the sidebar from any depth (the
   calendar, a list under it, inside a project), the agent's pane, the
   dashboard, keys, settings;
4. in the note itself, the overlay closes. The window shape stays, since it
   is tiled beside your work: there Esc closes the sidebar if it is open
   (something opened from it put the keys in the note).

Going back *inside* the sidebar is not Esc: `←` and Backspace leave a
project for the projects and a list for the calendar, as a file browser's
back. Until 2026-12-05 Esc backed out one level at a time, and the sidebar
opened again at the depth it was left, so closing it could take four
presses with nothing on screen to say how many.

## Back and forward: one history

`Ctrl+[` / `Ctrl+]` (Notion's and Craft's) and `Ctrl+Alt+←` / `Ctrl+Alt+→`
(Obsidian's) go back and on through what the middle showed (2026-10-28,
[keys-proposal.md](keys-proposal.md); links only before): a link followed,
the note ↔ the dashboard, a day before or after, a file or a PDF opened.
Going back lands where the cursor was. Opening or closing a side pane is not
a step, and a move made of several (the dashboard closing to go to a line on
another day) is one step, as it was before it began.
The mouse's own back and forward buttons do the same (2026-11-25); in a
PDF, back first returns from a jump inside it, as `Alt+←` does there.
Since 2026-12-06 the header says it: after a jump its line starts with
"‹ where Back goes" and the key, a click goes back, and the first jumps of
a run say the key in the status line
([explorations/peek-beside](explorations/peek-beside/README.md), with the
peek a click on a link now opens first and the sheet beside the note).

## Checkpoints: coming back lands where you left

Each pane keeps where its keys were: the note its cursor (and selection),
the dashboard its row, the calendar its day, the margin the box or the card.
Going back to a pane lands there.

When a pane closes with the keys in it, the keys go back to **the pane they
came from**, at its checkpoint. If you were in the middle of a line, opened a
block's conversation and pressed Esc, the cursor is back in that line, at
the letter where it was. Opening the keys from the agent's pane and closing
them returns you to the agent's pane. The page remembers this per pane
(`openedFrom`). If the pane you came from has closed since, the keys go to the
middle.

## Which keys are global

A key is global ("everywhere", the `any` place in `Shortcuts.js`) when it is
**about the page itself or where you are in it, never about the thing you are
on**: the zoom, the keys sheet, settings, the pane keys (the three digits
and the two toggles), the day's chat, home (`Ctrl+H`: today's note in the middle with the keys in it, the side
panes left open) and the page's shape (F11). Global keys are read first by every place's
handler (`anywhereKey`), including the boxes you type in, so none of them may
be a key a text field types or uses. That is why they all carry Ctrl or Alt,
or are F-keys.

Everything else is local to its place: writing and moving in the note, a
list's letters on the dashboard, the calendar's arrows. A local key may mean
different things in different places (Enter, Ctrl+E), but only one thing in
each, and the keys sheet lists each place's keys under it.

Days moved off the brackets for the panes (2026-10-23): the day before and after are now
`Alt+[` / `Alt+]` (and `Ctrl+PgUp` / `Ctrl+PgDn` as before). A chat has one
key since 2026-10-27 ([keys-proposal.md](keys-proposal.md)): `Ctrl+Enter`
opens this block's or this row's chat (`C` on the dashboard too), and
`Ctrl+Shift+Enter` the whole's, the day's chat from anywhere (in a note from
Files, that note's).

## The pointer follows the keys

Hyprland moves the pointer to the window you move to, so a click never lands
somewhere you did not expect. The page does the same inside itself: when the
keys change pane, the pointer moves into that pane, onto what is selected
there (beside the cursor in the note, the row on the dashboard, the day in
the calendar, the box you type in). That is **pane changes only**, the
default since 2026-11-20; with **every selection** (the default until then)
it also follows each row the keys move to in a list.

It never moves while your hand is on the mouse (moved in the last moment),
never while you type in the note, never when it is already on the thing, and
only while the page's window is the active one. It uses Hyprland
(`hl.dsp.cursor.move`). Settings → The pointer (picked with ↑↓, changed with
Enter or Space, since settings became a list on 2026-10-28) has
*every selection*, *pane changes only* or *off*, kept as `pointer` in
`settings.json`. On Windows it is *off* unless set (2026-11-25): Windows
shows the pointer while the keys move, where Hyprland hides it on a key, so
a warp there looked like the pointer jumping on its own.

Hover hints follow the hand the other way round (2026-10-30,
[hints.md](hints.md)): a key puts them away until your hand moves the
mouse, so a row the pointer is warped onto never opens its hint.

A press counts as the hand too (2026-11-25): a click on a control the
pointer already rested on, just after typing, moved nothing, so a pane the
click changed to warped the pointer out from under the hand. And the
moment after a warp, when the pointer's own motion is not taken for the
hand, starts only when a warp is sent: with the window not the active one
there is none, and the hand's real motion was ignored all the same.

## The mouse (2026-11-25, the mouse pass)

An outside review read the page as a Windows user would, and nearly all
of it held on Omarchy too, since the panes are one code base. What came of
it, besides the clicks above and the hover marks in [hints.md](hints.md):

- **A drag never pans a list.** Qt's lists scroll under a mouse drag, as a
  finger would on a phone, so a little jitter in a click scrolled instead
  of clicking. Every list takes `acceptedButtons: Qt.NoButton`: the wheel,
  the touchpad (`TouchScroll`, now on every list) and the bar scroll it.
- **A bar at each list's edge** (`ScrollMark.qml`): how long the list is,
  where you are, a handle to drag. Nothing at rest or when everything fits;
  a thin line while the list moves; wider under the hand. Nothing is drawn
  under it (2026-12-02: cards ran their border under the line): a list
  either keeps its bar in the padding beside its content (`Page.barLane`,
  the content as wide as before, e.g. the chats, the sidebar, the sheets,
  a paper's pages) or leaves it room while it shows
  (`width: flick.width - bar.lane`, e.g. the board's columns, the
  switcher). The live test checks it (`barOverlaps` in
  tests/page/harness.qml; tests/page/shots.py prints any it finds).
- **Ctrl and the wheel is the zoom, everywhere**, as `Ctrl+=` and `Ctrl+-`;
  a PDF sizes its own pages. It was three things: the PDF's zoom, the
  sidebar's spaces (now the sideways swipe only) and a plain scroll.
- **The wheel stays in a box over the page**: the switcher and the PDF's
  boxes no longer scroll what is under them at the end of their list.
- **A right click on words** (`EditMenu.qml`): in the note, cut, copy,
  paste and "select more" (Ctrl+A's ladder); on a chat's words, copy,
  reply and select all. Each with its key beside it, so it teaches the keys
  as the hints do; it never takes the keys, so the selection stays, and a
  key puts it away. Since 2026-12-09 the note's offers only what applies
  where it was clicked: on words selected, also bold, italic, code and a
  link; on a line, its box (tick, untick, make it one), its date, private,
  and undo while there is something to undo; the block's chat only where
  Ctrl+Enter would chat. A right click on a box or its date pill gives
  their own: tick, another date, clear the date (for a day to work on it,
  another day, take it off).
- **Words selected in a chat** copy with `Ctrl+C` (and reply with
  `Ctrl+R`) wherever the keys are: the note, the dashboard (where `Ctrl+R`
  stays its plan) and the sidebar too, as from a PDF since 2026-11-19.
- **A drag past the note's edge** keeps selecting, faster the further out.
- **A link in the note** says where it goes under the hand; Alt and a click
  puts the cursor in it to edit it, where a click always followed it. A
  click to peek leaves the cursor just past the link (2026-12-09), so it
  stays drawn under the card instead of opening to its address.
- **What looked clickable is**: an answered block's bar in the note's
  gutter opens its chat (as the dashboard's does); a deadline's date pill,
  in the note and on the dashboard, asks for its new day (`Ctrl+D`, `D`);
  the sidebar's ○ ticks a deadline; the search sheet's horizon has ‹ ›.
- **What did not act no longer looks it**: a key that cannot be moved shows
  no hand; a check-in row's words now bring the keys to it.
- **A click means one thing**: what the agent raised is dismissed by its
  own "dismiss" word or Enter, never by a click on the row.
- **A box asking something** ("when?", "name?", the dashboard's) closes
  on a click outside it, as Esc does; the keys stay where the click put
  them. A click, not the keys leaving: the page moves them itself on its
  way, and that closed the box under the keys (Windows' CI caught it).
- **Wider hit areas** on the header's words, the PDF's foot, the cards'
  accept, decline, undo and helpful, and the dashboard's pills.
- **In a PDF**: Shift and the wheel move a page sized past the fit
  sideways; a click on a page brings the keys to it; find, go to page, the
  project question and the acronyms close on a click outside them (a
  reading note with words in it waits for Enter or Esc). A plain wheel
  and the touchpad scroll its pages as Qt scrolls the note (its own fixed
  steps went about 2.7 times as far on Windows, which sends a touchpad as
  wheel steps; measured on the ThinkPad).
- **A paper's marks** in the agent's pane: a click goes to the mark, as
  before; "chat" on the row (on the one selected and the one under the
  hand) asks about it, where a double click did after the click had
  already jumped.
- **The second pass** (2026-11-25, the same review read again, on Windows
  and here):
  - a drag held past the note's edge keeps selecting and scrolling while
    the pointer rests there (it stopped after one step);
  - the right-click menu is on every box typed in (`FieldMenu.qml`, Qt's
    own menu put aside), on the blank page below a note's last line, and
    on dashboard rows, where it lists what the row's keys do: rename,
    priority, set aside, follow its link and the rest, each with its key;
  - while that menu is open ↑↓ pick in it, Enter does, Esc closes it and
    nothing else (Esc also cleared the selection under it); it no longer
    closes on the release of the click that opened it;
  - Ctrl and the wheel zoom the page beside a PDF too, the PDF over it;
    Shift and the wheel on a PDF that fits does nothing (it jumped down);
  - the scroll bars show a faint line at rest when there is more; the
    note's sits in the sheet's margin, clear of the date pills;
  - the `@` lists and the sidebar's "new project" close on a click outside,
    as the other boxes asking something do;
  - the note's date pill and its gutter bar light under the hand, the pill
    names its key; a PDF mark shows the hand; "thinking" says Esc stops it.
- **The third pass** (2026-11-25, the review once more):
  - the right-click menu is as wide as its widest entry (long dashboard
    labels ran under their keys), and a long label is cut with "…";
  - its keys come first in the chat boxes too (the day's and the margin's
    ran theirs first, so Esc cancelled a reply under the open menu);
  - the dashboard's ⌕ box has the menu too; a box typed in lights under
    the hand only, as every hover mark (it lit while the keys typed);
  - Ctrl and the wheel over the switcher or a PDF's own box zoom the page,
    not the PDF under it; Paste in the note's menu is dimmed when there is
    nothing to paste; the first rating says ✓ as the follow-up's does;
  - the popups no longer light what is under a still pointer when a key
    opens them, and a long press on a button shows one hint, not two.
- **The tray on Windows**: a double click on the timer's or the deadlines'
  icon opened the popup and closed it at once; a click alone counts now,
  and the popup takes the keys back when the double click's second click
  hands them to the taskbar (it put itself away as if another window had
  been clicked).
  The timer's middle button skips, as on Omarchy's bar.

## The same act, the same keys (2026-11-25, the keyboard pass)

An outside review of the keys, asked from the Windows side, found few keys
that were hard to learn. Most of what it found was the same act taking
different keys in different places, or a key the page names that did
nothing. The rule since:

- **Every list** answers to ↑↓ and `j` `k` for a row, `Home` and `End` for
  the first and last, and `?` for the keys (`Shortcuts.js`, the fixed row
  "In every list"; `Page.listStep`). That means the dashboard, the files, a
  paper's marks, the export, settings and its four sheets, and the margin's
  cards. The sidebar's lists keep ↑↓ only, because there a letter finds a
  project. So the project's page and week are `Alt+P` and `Alt+W` on a
  project and inside one. Bare `p` and `w` worked only inside one.
- **The acts on a row:** `F2` renames wherever `Ctrl+E` does. `Del` and
  `Backspace` both remove or cancel. `Space` ticks a deadline on the
  dashboard, in the sidebar's list and in the deadlines popup. In the popup
  `Enter` goes to its line, as everywhere in the page; before, it took both
  keys. `Ctrl+L` ticks everywhere, as in the note.
- **One find:** `Enter`, `↓` or `F3` for the next match, and `Shift+Enter`,
  `↑` or `Shift+F3` for the one before, in the note's find and a PDF's. A
  PDF's find read its keys itself, so a key moved in the sheet did not
  reach it. The note's find (2026-12-09) lets go of case and accents
  ("uber" finds "Über"), finds a citation or a paper's link by what it
  shows ("Gero 1996") as well as by its key, and has ↑ ↓ × for the mouse
  beside its count, each naming its key; "N in folded lines" is a click to
  the whole day, on the first of them. `Esc` in the note closes find first,
  after a click into the note at a match. `Ctrl+Alt+F` opens a replace box
  under it (`Ctrl+H`, most editors' key, is today's note here): `Enter`
  replaces the match and goes on, `Ctrl+Alt+Enter` replaces every one, each
  one step to undo. A match across a bold word's markers or behind a
  citation's label is stepped over and said, never cut.
- **Keys Windows and GTK programs share:** `PgUp`/`PgDn` move a screen in
  the note, and with Shift they select. The note is a column of one-line
  fields, so no field could do it, and the keys did nothing. `Ctrl+Del` at
  a line's end joins the next line, as `Ctrl+Backspace` at its start joins
  the one before. `Ctrl+S` saves at once and says so; it used to do
  nothing, and every hand presses it. `Shift+F10` or the Menu key opens
  the right-click menu at the cursor or on the dashboard's row. F10 is a system key on Windows: Shift+F10
  became Windows' "context menu" message and then its menu mode, and the
  page never heard the key. The host takes it at the message and gives the
  page the key (`windows/menukey.py`, found on the ThinkPad 2026-11-26).
- **Global keys reach every box,** including the PDF's "go to page" and the
  card shown when the page cannot start. `F11` leaves the keys in the pane
  they were in; it used to send them to the note, even a hidden one. `Ctrl`
  held while the window loses the keyboard puts its keys away. Before, the
  release went to the other window and the keys stayed on screen.
- **Each popup says its keys** in a line at its foot, the timer's as the
  deadlines' does. They follow the shell's grammar (Enter and Space act,
  `x` cancels, Tab goes to the other popup), since on Omarchy the popups
  are the shell's, not the page's. They are not in the keys sheet.
- **The popups, once more** (2026-12-09, the widget audit):
  - the deadlines popup ticks with `e`, Space or `Ctrl+L`. It had `d` too,
    which is "due" on the dashboard's cards, so `d` went. `s` hides, as the
    dashboard's `S` sets aside, and `m` opens the dashboard when "+N more"
    shows (the line names it). "… brings it back" is a click as well as
    `Ctrl+Z`, and the right button on its bar icon opens the dashboard, as
    the page's own icon does;
  - the timer's time field, at idle, shows a blinking caret while it takes
    minutes, and Space starts what is typed or the usual length, as Enter
    does. A reset or a skip is said for eight seconds, "Reset · u takes it
    back". `u` or `Ctrl+Z` (or a click on the line) brings the session
    back, as `pomo undo` does from a terminal: within two minutes, and
    until the timer does anything else. A skip that counted a session
    takes that back too.

### Omarchy and Windows

The page's keys are the same on both, written once in `Shortcuts.js`.
These differences remain:

- **The system key** is `Super` on Omarchy and `Win` on Windows. The six
  keys that reach the page from anywhere are `Super+Alt+…` and
  `Win+Alt+…`: the same letters, kept by Hyprland on one and by the host
  (`windows/winkeys.py`) on the other. The keys sheet names the system
  each belongs to.
- **AltGr.** Windows sends AltGr as `Ctrl+Alt`, where Linux has a key of
  its own for it. Measured on the ThinkPad with a German layout
  (2026-11-25): AltGr+Q arrives as `Ctrl+Alt` with `@`, and a real `Ctrl`
  held with it cannot be told apart. So the page counts `Ctrl+Alt` with a
  character as typing (`Page.typing`). Before, `@ \ [ {` typed over a
  selection of several lines, into the sidebar's find or into a paper's
  marks were lost. Qt's `windows:altgr` option does not help: it reports
  AltGr apart, but drops the Ctrl held with it. Two keys therefore cannot
  be pressed on Windows with such a layout:
  - `Ctrl+\` and `Ctrl+|`, the side panes' toggles. `Ctrl+1` and `Ctrl+3`
    open a side pane and go there, and `Esc` closes it.
  - `Ctrl+Alt+2`, the dashboard, in a box that takes typing (the note,
    a chat). Windows types `²` for it there. `Ctrl+2` from the note flips
    to the dashboard.

  Either can be moved in the keys sheet. On Omarchy, AltGr is a key of
  its own, and both work. Since 2026-12-09 a digit key held with Ctrl,
  Alt or Super is read from where it sits (its scan code), not from what
  the layout types for it: outside a box `Ctrl+Alt+1`…`3` work on a
  German or French keyboard, and a French `Alt+-` is `Alt+6` everywhere
  but the agent's pane, where it rates the answer. In a box the
  character still types (a French `#` is AltGr and the 3 key).
- **The deadlines popup** is `Super+Alt+U` and `Win+Alt+U` since
  2026-11-25. Windows 11 keeps `Win+Alt+D` for its clock and never hands
  it over, so `D` was dead on every fresh Windows install. `U` is free on
  both systems, and sits beside the timer's `O` and `P`.
- **The pointer** follows the keys on Omarchy, and Hyprland hides it while
  you type. Windows shows it while the keys move, so there it stays put
  unless Settings → The pointer says otherwise.

## Not yet

- Several sheets still read raw keys that cannot be moved in the keys sheet
  (Esc/Enter/arrows in keys, settings, the notebook, the agent's permissions
  and the search folders; Enter/Esc in the "when?" and name boxes).
  They behave by the Esc rule above and by "In every list", which the keys
  sheet shows, but are not listed per place.
- The popups' keys are the shell's and cannot be moved.
- In the note, `Home` and `End` go to the start and end of a wrapped line's
  row as it is drawn. With a selection across lines they go to the line's
  start and end.
- The test window never has the keyboard, but the page's own focus is real
  in it, so `tests/page/run.py` checks which panes open and close and where
  the keys land (`here`: Alt+←/→, the bracket keys, a sheet giving the keys
  back to the pane it was opened from, the note's cursor back at its letter,
  the middle when the pane they came from has closed, the calendar's keys).
  The frame and the pointer are checked in the live page. The overlay takes
  the screen and the keyboard, so its checks run only with `--overlay`.
