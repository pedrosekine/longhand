# The dashboard as a week, and a space for each task

**Status:** decided with the student on 2026-12-01, after four rounds of
mockups and prototype screenshots, and built the same day: the week, the
board, the one-line head, stable task ids (`docs/tasks.md`) and the task's
space, first slice: Enter opens it, Shift+Enter goes to the line. The
agent's steps kept in the space, and its tools there, are next. The prototype every shot here came from stays on the
branch `explore/dashboard-week`, behind `LONGHAND_DASH_STUDY`, with its shot
script; 22 tasks across four courses, on the Qt host.

## Why

The student found the dashboard's three panes the wrong shape for tasks.
Measured on the real page at 1100 px with the sidebar and a task's chat
open, the task titles had a third of the width. The calendar beside them
said nothing about the tasks, and the chat pane was mostly empty. At 760 px,
the pills covered the titles. The list itself was one long column of
two-line rows: at 1440 px about 10 of 22 tasks fit, and "no day yet" was
below the fold.

![before](before-list-1440.png)
![before, with the chat](before-chat-1100.png)

## What was tried

| View | Shot | What it showed |
|---|---|---|
| The week, a band a day, compact rows | `week-1440.png` | Tuesday to "not planned" on one screen; works at every width and beside the pane |
| The week in two columns, a planner's spread | `week-two-columns-1440.png` | All 22 on one screen; the right column is light when the weekend is |
| The board, a column a day, a rail for "not planned" and "later" | `board-1440.png`, `board-1100.png` | The week's shape at a glance; 150 px a column at least, so on a laptop four days and "+3 →" |
| A fortnight strip over the week | `fortnight-1440.png` | The only view with next week's deadlines at a glance |
| The board beside the agent's pane | `board-chat-1100-breaks.png` | Breaks on a laptop: three cramped columns, dates out of their cards |
| The chat as a sheet over the dashboard | `chat-sheet-1100.png` | Hides the days being planned around |
| The chat under its own task | `chat-under-task-1440.png` | The week stays in view; a long talk goes to the pane |

The first version of the board, five equal columns in a mockup, left about
100 px a day and Friday could not be read. Two fixes were drawn: two
columns of days (the spread), and a least width per column with the rest of
the week past the edge (the board as built).

## Decided

1. **Two views of the week: the board (`b`) and the week (`w`).** The
   "day" and "kind" orders go; the week and its "later" band cover them.
   Courses stay on the strip (`#`, the digits).
2. **Enter opens the task, not its note.** On the dashboard the thing you
   are on is the task, so Enter opening it keeps the 2026-10-15 rule ("Enter
   opens the thing you are on"). Going to its line in the note moves to
   `Shift+Enter`, which elsewhere already means "open it the other way".
   `Alt+Enter` still follows the link in its line.
3. **A space for each task.** Notes are the person's; a task's space is
   shared, and the agent works there. It holds the task's facts, its steps,
   what the agent found and drafted, and the chat.
   - **The agent's steps live in the space**, marked as the agent's (◇),
     not in the note. Something enters the note only when the person takes
     it.
   - **The line's facts** (do-date, priority) may still be changed by the
     agent, as `docs/agent.md` allows; **its words never**.
   - **How far it may go** (the levels of `docs/agent.md`, kept): work
     inside the space without asking; a change to the line's facts done,
     shown, and undone with one key; anything that leaves the machine (an
     email sent, a calendar invite) always asks. It works only while the
     person is in the page, and never sees anything private.
4. **The head of the dashboard is one quiet line** (`calm`, built in the
   prototype): the week's dates where "DASHBOARD" was, `week` and `board`,
   ⌕, the courses without counts, the agent's `◇ 3`. The counts, the
   "showing x of y" line and the check-in sentence leave the head; the
   check-in waits in the foot, and the foot names four keys and `?`.

![the week](week-1440.png)
![the board](board-1440.png)
![the week beside the chat](week-chat-1100.png)

## As built

The week, the board, the board beside a task's chat (its rail gives the
days its room), and a task's space (Enter):

![the week, built](built-week-1440.png)
![the board, built](built-board-1440.png)
![the board beside the chat](built-board-chat-1100.png)
![a task's space](built-space-1100.png)

## What it needs first

- **A task keeps its identity through edits.** A task's chat is keyed by
  its words today, so rewording it in the note detaches the chat. A space
  with work in it must not be lost that way: every task with a space gets
  a lasting id on its line, as a deadline has `^d30`. This is the item
  parked in `docs/tasks.md` ("a sent block's identity in the layer").
- **Where the space opens.** Beside the week it is the right pane, at every
  width. Beside the board on a laptop the pane breaks the board; to try:
  the rail hidden while a space is open, or only the task's day and its
  neighbours shown.

## Order

1. Stable task ids.
2. The task space: Enter, `Shift+Enter` to the note, the space in the
   right pane.
3. The week and the board for real: `w`, `b`, the board's keys (←→ between
   days, ↑↓ within one), the calm head, "day" and "kind" removed.
4. The agent's tools in the space, one at a time: steps with estimates,
   steps placed on the board without overloading a day, a brief or rubric
   turned into a checklist, what the notes and papers already say, a draft,
   a focus session on a step, what the person waits on.

## Not settled

- The fortnight strip: the head of the week view, or gone.
- The chat under its task: a quick word in place, the pane for a long talk?
  Drawn, not wired (typing still goes to the hidden pane's box).
- Compact rows lose the line that said where a task was written ("Thesis ›
  Essay 2 · written yesterday"), the 2026-10-15 answer to a title not
  understood days later. It should come back for the selected row, where
  selecting changes no row's size (the line under the list).

## The board beside today's chat (2026-12-02)

The ÖH afternoon: twenty boxes with no day, asked for today in the day's
chat, a card each. Accepting them one at a time showed three faults
(a screen recording):

- **A flash down every day column.** Each save made the columns again,
  and a new column's scroll bar, measured before its column had a
  height, drew itself the whole way down and faded. The columns are now
  kept (only their cards are drawn again), and a bar draws nothing while
  its list has no height (`ScrollMark.qml`, `tst_scrollmark.qml`).
- **Today re-sorted itself at every accept.** Boxes of the same day tie,
  and Qt's sort does not keep ties as they came. Every sort in `Next.js`
  now does (`steady`), so a day reads in the order its boxes were written.
- **Each card was about a box out of sight.** Beside a pane the rail of
  what has no day was hidden, so a card named a box that was nowhere,
  until it landed in Today. Now:
  - while the keys or the mouse are on a card, the board shows each box
    of that answer that would get a day as a dashed copy on that day,
    where it will stand: the card's own lit, the others faint; on "accept
    all", all lit. Accepting turns the copy into the box: nothing moves
    (`Page.boardPreview`, `Page.boardRows`);
  - the rail folds to a tab at the board's edge ("NOT PLANNED 21 ◇ 16 ›",
    the ◇ counting the boxes the chat's cards are about); a click or `U`
    (on the board, or on a card of the chat) shows it beside the pane,
    kept in `page.json` (`railBeside`); "‹ hide" folds it again;
  - the box the shown card is about is lit where it is, and so is the
    card's own row under it (the dashboard's proposal row, "◇ do today",
    which a copy does not carry).
- **Found on the way:** accepting a card wrote its line through the note
  open behind the dashboard, and the note took the keys back from the
  chat's box (it still counted a row as focused). A line written from
  elsewhere now leaves the keys where they are (`NoteEditor.replace`).

Considered and left: one card for a whole bulk answer (a list of the
boxes inside, `x` to leave one out). The copies on the board already show
the whole answer, and "accept all" already settles it; a grouped card
would be a second kind of card to learn.

**The agent's rows on the board (2026-12-02, later).** With the rail shown
beside the chat, every box had a second card under it, "◇ do today · ÖH
afternoon, as you asked": the proposal's row, drawn as a card like the
box's ("as if it was a task makes no sense"). On the board a row the agent
nests under a box is now a line in the box's card, in the accent; its why
and its two answers show when the keys or the mouse are on it, or while
its card in the chat is the one shown. The keys did not change: the row is
still in the list, so `↓` from the box stops on it and `Space`/`Del`
answer it. The week (the list) still draws it as its own indented row.
