# The task's card

**Status:** designed with the student on 2026-12-01 (evening) and its
first slice built the same night, on the branch `feat/task-card`: the
window, its fields and their keys, and the task's conversation inside it.
It continues `../dashboard-week/` (the week, the board and a task's space,
built that morning) and takes the place of the task's space in the right
pane.

![the card on the week](built-card-week.png)
![a day being typed](built-card-day-field.png)
![the card on the board, the keys in its chat](built-card-board-chat.png)

## Why

The task's space shows a title, its lines and a chat. The student wants a
real task detail, "closer to what Todoist is nowadays": when it is due, its
priority, its project, each one clickable and with a key, comments, and the
chat. And one consistent place where a task is talked about.

## Decided by the student

- **Priority keeps Longhand's five levels** (the Obsidian Tasks marks), not
  Todoist's four.
- **No labels:** the project is enough. **No reminders.**
- **The card is where a task is talked about.** The pinned pane (`Ctrl+3`)
  shows only today's chat and never becomes the task's, so the card holds
  the task's chat itself and floats beside the task.
- **Today's chat can still mention a task**, and do quick things to it
  (reschedule it, for one). Deliberate planning and action happen in the
  card.
- **Enter opens the card** on the dashboard. In a note Enter writes a new
  line, so there the key is `Ctrl+Enter` on the task's line (proposed; the
  student had no better one).
- **The card is one window, on the larger side, always in the same
  place**, whatever it is over. Everything under it goes darker, so the
  task is plainly the one thing in front; Esc leaves. Not a small box
  beside its row ("it looks like dialogue boxes"): it may cover anything,
  since what is needed is in the card.
- A paper keeps its chat in the pane for now; to look at again once the
  card exists.

## The card is the agent's sandbox (the student, 2026-12-01, late)

Asked how a paper is linked to a task, and how every Reflective Research
Diary reaches its template, the student added: the agent, asked in a
card, should find the old template and make this semester's, attached to
the series of tasks, "a little bit like artifacts on Claude". And then:

- **Inside the card the agent may make things without asking.** "If it is
  inside the agent sandbox, which is the task card, it is okay for it to
  create things." This is the rule of that morning (`../dashboard-week/`,
  "work inside the space without asking"), now said of documents.
- **What it makes lives in the agent's part of the vault** (`agents/`),
  and **is not shown in the main pane**: it is the card's, seen there.

Proposed from that, not confirmed: a document of the card is a plain file
under `agents/longhand/` in a folder of its task or its series, written by
local code from the agent's answer (the model still has no way to write),
and only ever inside that folder; it shows in a "Documents" part of the
card, marked as the agent's, in every card of the series; it leaves the
sandbox only when the student takes it (a copy into their own notes, or an
export). Order: the Documents part with `@` to attach what exists, then
series, then the agent making one (its prompt changes, so the evals).

## Proposed, not confirmed

- Todoist's comments are **the lines under the task in its note** (rule 1
  of `docs/tasks.md`: the person's words live only in markdown). The chat
  with the agent is a separate part of the card.
- Darker, not blurred: a blur is drawn again every frame, a darker tone
  costs nothing (principle 10, light on memory).
- **From today's chat to the card, by one key, never by itself.** When a
  message in today's chat is a plan for one task, the agent says so with a
  link; Enter opens the card with the question carried over and answered
  there, once. Nothing opens over what the student is doing unasked. There
  is one agent, not one per task: the card's thread is the same agent with
  the task as its subject, and it already knows what was said elsewhere
  (`convo_memory`).
- The agent's answers in the card change the card's fields in view, with
  one key to undo.
- New keys `d` (due date) and `m` (move to a project), both free on the
  dashboard on 2026-12-01; a small picker per field; `Tab` between the
  card's parts; a "what happened" list from the ledger and `pomo`.

## Open

- Which quick things today's chat may do to a task besides its day.
- Whether the hand-off from today's chat should open the card by itself
  (the student's first thought) or wait for Enter (proposed).

## As built (slice 1)

- **Enter on a task opens its card** (`TaskCard.qml`): one window over the
  page gone dark, 980 by 680 at most, centred, the same on the week and on
  the board. `C` or `Ctrl+Enter` opens it with the keys in its chat. Esc,
  or a click outside, leaves it for the row it was opened from.
- **The pane stays today's chat.** The dashboard keeps its width, and
  today's chat, when it was open, stays where it was under the dark.
- **Its fields, at the right:** due, do on, priority, project, how long.
  `↑` `↓` walk them and Enter changes the one the keys are on; each also
  has its own key, said beside it while the keys or the mouse are on it:
  `T` the day (`Shift+T` takes it off), `P` the priority, `D` the due date
  (`Shift+D` takes it off). A date is typed in words ("friday", "in 3
  days") and read back before Enter. `Space` ticks it, `F2` renames it,
  `Shift+Enter` goes to its line, `Ctrl+Z` takes the last change back.
- **What the note says under it** is listed, read only.
- **Its conversation is the one it always had**: the margin's own turns,
  box, cards and keys, drawn in the place the card keeps for them
  (`Margin.qml`, `inCard`), so nothing about the chat was written twice.
  `Tab` goes into it, `Shift+Tab` back to the fields.
- The keys are in `Shortcuts.js` (the place "in a task's card") and
  `docs/keys.md`; the live page test holds the card's rules
  (`tests/page/run.py`), and `tests/page/shots.py OUT --scene card` draws
  it.

## As built (slice 2, the same night)

- **A line of your own under the task** (`N`, or a click on "a line under
  it"): written into its note after what it already has, one level in, and
  listed in the card at once. These lines are where Todoist's comments go.
  Today's note is written through the editor (Ctrl+Z there takes it
  back); another day's through the same one-line writer the dashboard's
  other changes use.
- **Today's chat hands a task to its card.** With one task attached to
  the message in today's box (the row the dashboard is on, the box under
  the cursor, or one picked with `@`), `Ctrl+Enter` opens that task's card
  with the keys in its chat, and what was written is sent there, not in
  today's chat. The line under the box names the key while it applies.
  Nothing opens by itself, and no prompt changed: it is the page's own
  doing. What today's chat said about the task before is in the card too
  (`elsewhere`, as since 2026-11-18).
- **"Longhand Preview"** in the app launcher on xmg (the vault's
  `reference/bin/longhand-preview.sh`): what each machine runs, the newest
  build on both, or back to the released one.

![a line being written under the task](built-card-line.png)

**Not built yet:**

- A due date on a line bound as a deadline (`^dN`) is not changed from the
  card: its date is the store's too, with rules of its own
  (`docs/tasks.md`). `D` says so and where to change it.
- Project and "takes" are shown, not changed (`m` is not built).
- The agent's steps (◇) and "what happened".
- The card from a task's line in the note: `Ctrl+Enter` there still
  answers in the margin. It needs the card to open over the note (it
  opens over the dashboard now), and a decision on what becomes of the
  margin's answer to a box.
- The agent saying by itself, in today's chat, that a question belongs in
  a task's card: that changes its prompt, so it goes through the evals.
- The larger and smaller sizes: one size for now.

## Files

- `anatomy.html`: the card at full size, every part named, with the first
  four placements that were compared and the keys beside Todoist's.
- `placement.html`: the card as a small box beside its row, on the week,
  the board and in the note. **Set aside** by the student; its table of
  what is said where still holds.
- `modal.html`: the card as one window over a darkened page, and the
  hand-off from today's chat. The direction built.
- `built-card-*.png`: the card as built, from `tests/page/shots.py`.

The mockups use the same sample tasks as `../dashboard-week/`.
