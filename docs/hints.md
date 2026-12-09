# Hover hints: a study

_2026-10-30. Started from the student's observation: "when I am typing, I
don't really want hover reminders of what something means. I am focusing on
the keyboard content. Those are useful when my mouse movement is the focus
of the moment."_

The question this study asks is **where is the hand?** A hint is help for
the hand that is moving. On the mouse, a hover hint says what a click will
do and names the key that does the same: the mouse teaches the keyboard.
On the keys, a hover hint is noise over the words being written. When the
hands are on the keys, the help has to come from the keys.

## What the page does today

- 34 hover hints, every one built by `page.tip()` / `page.tips()`: what the
  thing does, then its key, read live from `Shortcuts.js`. The words are
  good. When the hint shows is the problem.
- Each one waits 400 ms (the shell's `PanelToolTip`), then shows, starting
  the wait over every time. Moving along the footer or the toolbar waits
  400 ms at each word.
- Nothing puts a hint away except moving the pointer off its thing: not a
  key, not Esc.
- Three ways a hint came up while the hands were on the keys:
  1. **The pointer follows the keys** (`pointer: every`, the default since
     2026-10-23). A move in a list warps the pointer onto the selected row,
     and 400 ms later that row's hint opens under it. Every j/k in the
     sidebar or the dashboard could bring up a box of keys.
  2. **The note grows under a still pointer.** Hyprland hides the pointer
     on a key press on this machine (`cursor:hide_on_key_press = true`),
     but Qt still counts the hidden pointer as hovering. Enter pushes the
     lines down, a checkbox slides under the spot, and "Tick or untick it"
     opens in the middle of a sentence, under a pointer you cannot see.
  3. **Rows that scroll or redraw** under a resting pointer do the same.
- One exception was already built in: the pointer is never warped while the
  hand is on the mouse (`handMovedAt`). Hints never had the same rule.

## What the benchmark apps do

| App / standard | Behaviour | Source |
|---|---|---|
| macOS, Windows | The pointer hides on typing until the mouse moves (`NSCursor setHiddenUntilMouseMoves`; Windows "Hide pointer while typing"). Help tags close on a key press. | [Apple](https://developer.apple.com/documentation/appkit/nscursor); [Ghostty using it](https://git.uoc.run.place/Applied-Software/ghostty/commit/954c4d7b56efe720930e93440d7d9f15bc2e1439); help tags from use |
| Hyprland (this machine) | `cursor:hide_on_key_press` is on: the system already says "typing = no pointer". | `hyprctl getoption` |
| Zed | `hide_mouse`: never / on typing / on typing and action. Hover popovers have a delay, a hiding delay and a "sticky" setting, as in VS Code. | [Zed docs](https://zed.dev/docs/nightly/visual-customization.html); [hover settings commit](https://git.secluded.site/zed/commit/497b6de85f11a6afeaa3593ce26d22e49e141b91) |
| VS Code | `editor.hover.delay`, `.sticky`, `.hidingDelay`; a key shows the hover from the keyboard (Ctrl+K Ctrl+I), so the keyboard gets the same help without the mouse. | [issue](https://github.com/microsoft/vscode/issues/62835); the key from use |
| Radix, React Aria | A first hint waits (Radix: 700 ms). Once one shows, the next shows at once while you move across (Radix: 300 ms window; React Aria calls it warmup and cooldown). Keyboard focus shows a hint at once. Hints are not shown for touch. | [Radix](https://radix-ui.com/primitives/docs/components/tooltip); [React Aria](https://react-aria.adobe.com/Tooltip) |
| Superhuman, IntelliJ Key Promoter X | Hover shows the key. After a mouse action that has a key, the app says the key for next time. Key Promoter can count, and suggests a key for an action you keep clicking. | [Superhuman help](https://help.superhuman.com/article/478-superhuman-command); [Key Promoter X](https://awesome.ecosyste.ms/projects/github.com%2Fhalirutan%2FIntelliJ-Key-Promoter-X) |
| Linear, Figma | The action's name, then its key, in every hint. Linear lights up the modifiers you already hold. | [setproduct guide](https://www.setproduct.com/blog/tooltip-ui-design); [community note](https://www.producthunt.com/p/hotkey-hint) (second-hand) |
| Emacs which-key | Keyboard-timed hints: pause after a prefix key and the next keys appear (default 1.0 s; faster after the first). Built into Emacs 30. | [which-key](https://github.com/justbur/emacs-which-key); [Emacs Redux](https://emacsredux.com/blog/2026/07/18/which-key-is-now-built-in/) |
| Office KeyTips | Press Alt and letter badges appear on the controls; type them to act. The keyboard's own way to see what can be done. | [Microsoft](https://support.microsoft.com/en-US/Accessibility/windows/use-the-keyboard-to-work-with-the-ribbon) |
| Notion | Block handles and the + appear in the gutter when the mouse moves, and are gone while you type. | From use; not confirmed by a source |
| WCAG 1.4.13 | Content shown on hover must be dismissible without moving the pointer (Esc), hoverable, and persistent. | [W3C](https://www.w3.org/WAI/WCAG22/Understanding/content-on-hover-or-focus) |

What they agree on:

1. **Typing puts the mouse's help away.** The OS, Zed and Notion hide the
   pointer and what hangs off it the moment a key is pressed, and bring it
   back only when the mouse moves.
2. **The mouse's help names the key** (Superhuman, Linear, Figma), which
   the page already does.
3. **The keyboard has its own help, timed by the keyboard**: which-key
   waits for a pause, KeyTips for Alt, VS Code for a key. None of them uses
   the pointer.
4. **A first hint waits; the next ones don't** (Radix, React Aria, macOS).
5. **Teaching works best right after the act** (Superhuman, Key Promoter),
   not before it.

## Design explorations

Ordered by how much each is worth against what it costs.

### A. Hints follow the hand — built 2026-10-30

A hover hint shows only while the hand is on the mouse. Any key except a
modifier alone puts every hint away and keeps them away until the hand
moves the pointer again (more than 2 px, not a warp). This matches what
Hyprland already does with the pointer itself. It fixes all three cases
above: a warp is the keys moving, a row sliding under a still pointer is
not a hand, and Esc (a key) now puts a hint away, which WCAG asks for. A
modifier alone keeps the hint, so "Ctrl-click: put its #tag at the cursor"
can be read while holding Ctrl. Opening the page by its key shows no hint
until the mouse moves.

`Page.qml`: `handOn`, `keysTook()` (called first in `anywhereKey`, which
every pane's keys pass through), the `handHover` handler; each
`PanelToolTip` adds `&& page.handOn`.

### B. Warm hints — built 2026-10-30

The first hint waits about 500 ms. While one is open, or for 300 ms after
it closes, the next one opens at once. Running the mouse along the footer
(today · keys · settings) or the toolbar then reads like one strip instead
of three waits. Built as `Tip.qml`, which every hint now uses: it wraps
the shell's `PanelToolTip` and holds both rules, A's gate and this delay.
The page counts open hints (`tipWarm`, `tipsOpen`, `tipCool`), and a key
cools the strip at once. The first wait went from the shell's 400 ms to
500 ms, since warm hints make up for it.

### C. Teach after the click, in the status line — built 2026-10-30

When the mouse does something that has a key, the status line says the key,
quietly: "next time: Ctrl+H". If the click wrote its own passing word, the
key follows it ("… · next time: Ctrl+L"). It uses the existing passing hint
(`showHint`), so nothing covers the page. This is the mouse-teaches-keyboard
idea at the moment it is most likely to stick.

As built:
- **Once a day for each action**, and never again once its key has been
  used three times (counted in `Shortcuts.js` when `hit()` matches).
- **Only keys that work from where you are**: actions whose place is the
  whole page or the note. A list's Enter, or a key that needs the
  selection somewhere first, is not worth naming. That leaves the seal,
  the date, today, pin, private, the note's chat, ask, the footer (today ·
  keys · settings), Time / Files, and the note's checkbox.
- A Ctrl- or Shift-click is a different action, so it names nothing.
- A hint says which action it teaches (`act` on `Tip.qml`); the note's box
  says so through the editor's `boxClicked`.
- Kept in the state folder as `taught.json` (action → times by key, the
  day last named). `taught` in the usage log says when a key was named, so
  stats can tell whether the key came into use afterwards.

### D. Hover marks follow the hand too — built 2026-10-30

The same gate for the faint `hoverFill` on rows. While the keys move, only
the keys' `selectedFill` shows. A list scrolled by the keys under a still,
hidden pointer then never paints a second, mouse-coloured row. This keeps
the 2026-10-19 rule that mouse and keys never read as the same thing, even
when the mouse isn't moving. Built wider than fills: every mark the mouse
paints, which also covers a button word's accent, a box's accent edge (in
the note and on the dashboard), the dashboard row's chat key, and the chat
field's hover border. In the note this matters most: a box that slides
under a still pointer is no longer lit. The editor gets `handOn` from the
page.

### E. A hint that fits — built 2026-10-30, as part of the look

The dashboard's task hint listed ten lines (open, done, reschedule, …): the
most complete hint on the page and the least read. It now lists the four a
row is most used for (go to the line, done, reschedule, chat), a rule, and
"Every key here" with its key. No hint is drawn over the words at the
cursor: the Ctrl badge for the block's chat sits at the line's right edge.

### F. Hold Ctrl — built 2026-10-30 (the canvas's direction 5)

The keyboard's own help. Hold Ctrl alone for 700 ms and its keys appear on
the things they act on, as small accent badges with the part of the key
after Ctrl (`KeyBadge.qml`): in the header, `\ sidebar` under the date,
`| agent` under the seal, and the keys under pin, private, the note's chat
and today. In the note, `L` over the box on the cursor's line and
`Enter  chat about this block` at the line's right edge (only where
Ctrl+Enter would chat: not in a private note or block, nor with no model
chosen, since 2026-12-09). On the dashboard's
selected row, `L` over its box, `E rename` by its words and `D when` under
its day. The rest goes in a strip over the foot of the middle (`Ctrl +  B
bold · I italic · …`), which takes the place of the dashboard's key line
while it shows. Any other key, letting go of Ctrl, the hand on the mouse,
or the page closing puts them away, so a quick Ctrl+S never shows them.
Office's KeyTips for placement, which-key for the wait. Keys are read from
`Shortcuts.js`, so a moved key is the one shown.

### D, kept everywhere — 2026-11-25, the mouse pass

An outside review found the rule held in half the lists. Now every row a
click acts on lights under the hand, gated on `handOn`, and nothing lights
without it: the files, the `@` list in the day's box, the search sheet's
horizon and folders, a paper's chips and marks, the PDF's find, acronym and
project lists, the tucked pane's strip, "thinking … stop", the dashboard's
date pills. The marks that lit with the hand away now wait for it: the
reply's echo and the words it lights above, "put back", the reply pill's ×,
the chat box's fill, the helpful row, the acronym's underline and the
PDF's tip (which now waits as every hint does, 500 ms cold, at once warm).
In the timer's and deadlines' popups, hover moved the keys' place; it
marks only what is under it now, and the keys' place has its own ring.
They have a `handOn` of their own since the second pass (2026-11-25): a key
puts their hover marks and button hints away until the pointer moves. A
deadline with no line to open shows no hover fill (its ○ still does), and
"waiting for a grade" lights as the rows do.

A hint names its key the page's way, keycaps and all (`page.tip`), in the
cards' and the PDF's last few that wrote it as words. A link in the note
says where it goes; a picked mark in the PDF gets a pill of its keys
(chat · the other kind · note · remove), as a selection does; a right click
on words gives a menu of their edits, each with its key
([navigation.md](navigation.md), "The mouse").

### G. Hints that graduate — the lines under the chat boxes, built 2026-11-30

Once a key has been used for an action some number of times, its hover
hint drops the key, or the hint goes quiet for that action. This needs the
usage log and a threshold. Watch A–C in use before building it: it may not
be needed.

Built for the line under the day's box and the margin's, from the
student: "there is so much text in there that I don't read anything …
even if just hiding everything behind the keys panel". `page.footKeys`
takes the line as `[words, action]` pairs and says each key until it has
been used three times (C's count, `taught.json`, folded in every 15 s
while the page shows), then leaves it to the keys sheet. What is not a
key stays (how many replies), and the way to the keys sheet always stays:
someone new reads what the box can do, someone who knows it reads
`Ctrl+/ keys` and nothing else. Typed signs count as keys: an `@` or `^`
picked from its list, a chip let go with Backspace (`page.learnt`). A key
that applies only now is said only now: Backspace at the box's start
while there is a chip, and "Backspace again lets it go" once one is
marked, which is a state, so it is always said. Hover hints are not
graduated: the mouse is how a key is learnt (C), and they show only for
the hand. Next, if the chat's line reads right in use: the dashboard's and
Settings' feet.

## The look (2026-10-30)

Six directions were mocked up on a canvas, "Longhand hover hints", in
Birnbaum with iA Writer Quattro S, each at three moments: the mouse on
"private" in the header, on a box while writing, and on a dashboard row.
- **0 · As built:** the shell's box, a 1 px edge in the full text colour,
  the loudest line on the page.
- **1 · Keycaps:** the darker paper, a faint edge, the words on the left
  (after ": " a second line in faint ink), each part of the key a cap.
- **2 · Margin note:** no box; a faint line beside the thing.
- **3 · The status line:** the hint in the date's place.
- **4 · Only the key:** the word is the hint; just the key appears.
- **5 · Hold Ctrl:** badges for the keyboard (F).

**Chosen and built: 1 and 5** (the student's call). The mouse gets keycaps
(`Tip.qml` reads the existing `tip()` text, so no hint changed shape), and
the keyboard gets Hold Ctrl.

## Recommendation

A to F are built. G is built for the chat boxes' lines; the other feet
wait on how that reads in use.
