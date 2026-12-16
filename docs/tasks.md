# Where a task comes from and where it goes

**Status:** decided 2026-10-17, after an investigation and a grilling
(2026-10-16/17). This is the reference for how tasks stay consistent across
the note, the dashboard, the bar popup and `pomo`. It amends principle 2 of
`diary.md` and retires the 2026-10-10 "remove it too?" prompt.

## Why this exists

The student found tasks in the dashboard with no project that could be
neither opened nor deleted, and asked for a system that can be trusted:
where every task comes from and where it goes, and a deleted block taking
its tasks with it everywhere. Reading the code and the live store turned up
one cause under several symptoms — the same task kept in two copies (the
note line and `deadlines.tsv`) with a sync between them, and the sync was
where tasks went missing:

- **Two answers to "which project".** The store learned a project only from
  a `#tag` on the line; the notes also let a heading claim it. Five
  deadlines under `# Research Proficiency #respro › Building blocks` were
  respro to the notes and nothing to the store, and the dashboard showed the
  store's answer.
- **Enter did not go to a line on another day.** It unfolded a preview, while
  the keys sheet said "Go to the line". Every row of the "No project" band
  was from an earlier day, so none could be reached.
- **Delete did nothing on a deadline row**, silently.
- **Three ways of finding a line again.** Ticking matched the exact words,
  the list trimmed trailing spaces, dropping compared normalised words — so a
  line ending in a space could be dropped but not ticked.
- **Deleting a bound line asked "remove it too?", default no**, and typing
  past it counted as no; the deadline stayed, pointing at nothing (it
  happened once, 2026-10-13). **Deleting a block with several bound lines
  asked about the last one only** — the prompt was overwritten in a loop and
  the rest stayed silently. **A cut line never asked.** **Edits outside the
  page** (Obsidian, a deleted note) were never noticed. **A deadline whose
  line was gone** opened its note and put the cursor nowhere.

## Three ways to have "the same task" in many places

| | Where the task lives | How a block is known | Plain files? |
|---|---|---|---|
| **Org-mode agenda, Obsidian Tasks, Obsidian Bases** | The line in a file; lists are views that write back to it | By place and words | Yes |
| **Logseq (file version), Obsidian block links** | The line in a file | A stable id written into the file (`id::`, `^abc`), only on blocks something refers to | Yes |
| **Tana, Roam, Logseq's database version, Notion** | A record in a database; the page is a view of it | Every block has an id from birth; a block can be shown in many places, with typed fields | No |

The fourth arrangement — two copies kept in sync, what the Todoist and
TickTick integrations for Obsidian do, and what Longhand did — is the one
that drifts. In software terms: a single source of truth with derived views
does not drift, and two writable copies only stay reliable with machinery
(CRDTs, an event log) a notes tool does not need.

The database model is the most capable: a project's notes are a saved
search, a block shown in two places is one block, and an agent's
conversation hangs off a block's id and survives any edit. It is also the
one that breaks what Longhand is: notes Obsidian reads (the README),
principle 1 (plain files, no daemon), files a sync tool can carry, and
privacy that is easy to prove because the payload is assembled from files.
**Longhand takes the middle row**: the files are the truth, and the blocks
something refers to carry an id, so the views can feel like Tana without a
database.

## Two layers and their contract

- **The markdown layer** is the notes. Obsidian reads and edits them fully.
- **Longhand's layer** is everything around them: the deadline store, the
  ledger (`~/.local/state/longhand/ledger.json`), the agent's conversations
  (`agents/longhand/daily/<date>.json`), the usage log, the dashboard and the
  project views. Obsidian never sees it and never has to.
- **Between them**, marks that are plain markdown but mean more here:
  `#respro`, `📅 2026-11-20`, `⏳`, `^d30`, `[est:: 2h]`.

The contract that keeps the two compatible, however rich the layer grows:

1. **The person's words only ever live in markdown.** The layer holds what
   the system records or works out — ids, history (done, cancelled, grades),
   the agent's conversations, indexes, views — never a sentence the person
   wrote that is not also in a note.
2. **Marks read as plain text.** Strip Longhand away and every note still
   says everything that was written.
3. **The layer comes after the markdown and repairs itself.** An outside edit
   can break a link in the layer, never the words; Longhand notices and
   brings the layer in line.

Ids are never seen in Longhand (the page lifts `📅 … ^d30` off a line and
draws a date pill); Obsidian shows them as text. Simplicity is a
constraint: nothing here may put ids, or any new mark, in front of the
person inside Longhand.

## The rules

1. **The note line is the task.** The page, the bar popup and `pomo` all
   change a line through one line-writer, so editing in one place edits it
   everywhere. The store becomes a ledger of what a line cannot hold.
2. **Who owns which fact.** The line owns whether a deadline exists, its
   words and its project; the date and done/not-done may change on either
   side (the popup ticks while the page is closed, Obsidian ticks while
   Longhand is closed), and the side that changed since the two last agreed
   wins. The ledger keeps what they last agreed on. Grades and the time a
   deadline was done or cancelled are the ledger's alone.
3. **Identity by kind.** A deadline keeps its tag in the line (`^d30`): it
   survives any edit, Obsidian included, and Obsidian can link to it. A block
   sent to the agent is known only in the layer (its words and place,
   followed through every edit in the page), so prose never carries a tag;
   a heavy rewrite in Obsidian may lose its conversation, which costs little.
4. **A deadline is cancelled exactly while no note holds its tag.** Deleting a
   line or a block cancels its deadlines; pasting the line anywhere, or
   undoing, brings them back as they were. Cutting and moving need no rule of
   their own. Nothing is erased from the store: cancelled is history.
5. **The person is told, never stopped.** A passing word under the cursor,
   where the page already says such things ("2 deadlines cancelled with
   their lines · Ctrl+Z brings them back"), that waits for nothing,
   and cancelled rows that stay in the dashboard until tomorrow, as done ones
   do. The yes/no prompt is gone.
6. **Edits made elsewhere are caught when the page or the bar popup opens.**
   Nothing watches in the background (the watcher was refused on
   2026-09-17).
7. **A deadline born without a line** (an accepted agent proposal that
   matched no checkbox, `pomo deadline add`) waits in a "not in a note yet"
   band and counts as the agent's. Renaming it lets the person write over the
   agent's words; Enter writes it into today's note, which makes the act the
   person's. The ledger keeps its origin and the agent's first wording —
   the check writes them down when it sees the deadline waiting, and the
   page tells it (`--waiting`) when one was written in before any check
   ran — and
   the row says "from the agent · rewritten by you" once it has been. A done
   deadline that never had a line (the first two, from before binding) is
   history and stays out of the way.
8. **The dashboard acts on every row the same way.** Enter opens the task's
   card over the page (2026-12-01, `docs/explorations/task-card`; that
   morning its space beside the list, and until then its line), and
   Shift+Enter goes to the line, on any day. Delete cancels it: the line becomes `- [-] … ❌ <today>` and
   stays in the note, because deleting words happens only in the note.
   `Ctrl+E` or `F2` renames in place (Todoist's and Obsidian's keys for it;
   F2 since 2026-10-28) — the one other place
   besides `t` where the dashboard takes typed words; details stay in the
   note, as indented lines under the task, and the row says how many lines
   it has. One way of finding a line again everywhere.
9. **Project:** the line's own `#tag`, else the nearest tagged heading above
   it, else none. The store's project is copied from this, never set apart
   from it.
10. **An empty box is not a task.** `- [ ]` with no words is a leftover.

## Where a task comes from, and where it goes

| Born | Lives | Ends |
|---|---|---|
| A checkbox typed in a note | the line, and its silence clock in the layer | ticked, cancelled (`[-]`), or the line deleted; out of the dashboard (never the note) after 7 silent days, 30 for a task |
| A checkbox with a date at its end (bound as the line is left, or at once with Tab), or Ctrl+D | the line, tagged `^dN`, plus its ledger entry | done; cancelled by Delete; cancelled while its line is gone; stepped aside (hidden) when still open a fortnight past its date |
| An agent proposal accepted, matched to a checkbox | that line, as above | as above |
| An agent proposal accepted, no checkbox matches | "not in a note yet", origin agent | written into today's note (then as above), or cancelled |
| `pomo deadline add` | "not in a note yet" | as above |

## Boxes inside quotes and callouts (2026-10-27)

A box can stand inside a quote or a callout (`> - [ ] call mum`). Its `> `
layers are part of its lead and never of its nesting: nesting holds inside
the quote and never crosses its edge, and a box's details stay inside its
quote. `task.py` and `Task.js` read it the same way, as twins, and
`test_task.py` holds them to it.

A box inside a `> [!private]` callout is **private**. So is a box on a day
marked private, or on a day before the agent's horizon.
- **The dashboard** lists it, with a lock.
- **Nothing of the agent's** is offered on it: its row shows no "chat", and
  Ctrl+Enter, C and Alt+→ say so instead.
- **The agent's readers** (`visible_only`) never carry it.
- **Deadlines** (the student's call): a box in a private block never
  becomes one, however it is dated. The date stays words on the line, so
  nothing of it reaches the deadline list the agent reads.
- **A box that was already a deadline** when its block became private stays
  one. Ctrl+P says so rather than quietly unbinding it.

## How it is built

- **`longhand-check`** (`cli/longhand-check`, Python) is the line-writer and
  the check: it reads every daily note, finds each tagged line, and brings
  the store, the ledger and the lines in line with each other by the rules
  above. It changes only a line's facts (its tick, its date tail, a stale
  tag) and never its words. It is a program of its own, not the agent
  runner: `longhand-agent` keeps refusing to write under the daily folder,
  which is how the agent can say it never touched the prose.
- The page runs it when it opens and after an edit takes a tagged line away
  or brings one back, telling it which note is open so the page writes that
  one itself (it is live in the editor). The bar popup runs it when it opens
  and after it changes a deadline. `pomo`, run by hand in a terminal, runs it
  after a change.
- `cancelled` is a status of the store, beside open, done and hidden, with
  the time it was cancelled in the done-at column.

## One number, one deadline, on every machine (2026-11-28)

A deadline's number is what its line, its log events and its links mean, so
two machines must never give one number to two deadlines. Each store hands
out numbers itself, and on 2026-11-24 a third machine, its store new, gave
its first deadline #1: the logs folded it into the other machines' #1, a
different deadline, done and graded, which lost its words and lent the new
one its grade. Two rules now:

- **`pomo` numbers past the logs.** A new deadline's number is past its own
  store's, its high-water mark's, and every number in the vault's deadline
  logs (`pomo`, both the bash one and the port, read the config for them).
- **The check undoes a clash.** Two machines offline at once can still each
  number one; when the logs carry two births of one number that are two
  deadlines (different words and line), the one born later moves to a new
  number — in the store, on its line (`^dN`), and in the logs, which are
  told the number is the first one's again and which one moved
  (`dsync.clashes`, `renumber` in `longhand-check`). One of its own
  machines does it, or any machine once it is a day old; never while its
  line is in the open note or before its note has arrived. The page says
  so in a passing word.

## A machine that joins, and one that stays open (2026-11-30)

The Mac, set up afresh on 2026-11-28, showed none of xmg's 57 deadlines
while every note arrived. Its store did not exist yet, and the check,
which takes a store that is not there for unknown rather than empty
(above), stopped at that on every run — so it never read the logs either.
Three rules now:

- **A machine taking part for the first time joins.** No store and nothing
  agreed with the logs yet (`deadlines.synced.json`): the check takes the
  store as empty, brings every machine's deadlines in from the logs, and
  leaves a store behind. A machine that has synced before and lost its
  store is still stopped, and told how to join afresh.
- **A deadline from another machine whose note is not here at all waits
  for it.** It was never seen on a line here, so a missing line is not
  this machine's to call gone; the machine that saw the line go cancels
  it, and that comes through the logs. (A note that is here without the
  line still counts after the quarter-hour given above.)
- **The page looks again while it stays open:** when its window comes to
  the front, and every five minutes while it shows, at most once a
  half-minute — a window on a Mac or Windows stays open for days, and
  looked again only when a note was loaded or edited.

An audit of the logs the same day found five more ways for the machines to
part, each closed and tested (`tests/test_dsync.py`):

- **What came in is kept at once.** The check wrote down what it had
  agreed with the logs, and when a deadline arrived, only at its end; one
  failing halfway forgot both, then logged what it had taken in as its own
  change and undid the other machines' newer ones, or cancelled a deadline
  whose note was on its way.
- **A deadline adopted from its line is a seed** in the log, weaker than
  any change: the line does not know its grade, a hide or when it was done,
  and the adoption's empty values had won over the maker's.
- **Renumbering keeps the kept one's later doings.** From the time the
  other deadline's values could reach its machines, only a field that
  repeats the other one's value is left out, not every change.
- **Two births are one deadline by their line, or by their words in one
  project** — not by words alone: "Assignment 1" of two courses were folded
  into one.
- **A machine set up afresh under its old name writes a log of its own**
  (`<host>-2.jsonl`, kept in `deadlines.host` and `proposals.host`): in its
  old self's log, a number the two gave to two deadlines was never seen as
  a clash.

And the store reads alike everywhere: both `pomo`s turn every control
character in a title into a space (the bash one wrote JSON the check could
not read), and every log is read and written as UTF-8.

## A task's lasting id (2026-12-01)

The dashboard is becoming a week and a board, and Enter on a task will
open a space of its own where the agent works
(`docs/explorations/dashboard-week/`). A task's chat is found by its words
today, so rewording it in the note detaches the chat; a space with work in
it must not be lost that way. So a task gets an id, as a deadline has one:

- **`^t` and six letters or digits, last on its line** (`- [ ] reread §3.2
  ^tk3f9q2`), where Obsidian reads a block id. Drawn at random rather than
  counted, so two machines never give one id to two tasks (deadline numbers,
  handed out per machine, did on 2026-11-24).
- **A deadline keeps it too.** The id is the task's; a deadline's `^dN` is
  the store's. A task bound as a deadline keeps its `^t` before the `^dN`,
  which stays last, where Obsidian and the store's links point
  (`- [ ] essay 📅 2026-12-04 ^tk3f9q2 ^d31`). The two are one tail: every
  fact written on the line goes before both (the page's `Task.js` and
  `Bound.tail`, the check's `with_state` and `with_due`).
- **Hidden in Longhand**, as `^dN` is, and no part of a task's words: its
  title, its identity (what its conversation and its clock are found by)
  and finding its line again all leave it out, so an id written on a line
  changes nothing that was found by its words. Every writer keeps it last.
- **Given only when a task needs one** — its space opened, or the agent
  working in it — never to every box, so a note that is only notes carries
  no ids.

Built in two slices, the same day.

**The mark:** `Task.js` and `task.py` read it (`tid`), `Rows.js` hides it,
`Task.withTaskId` / `Task.newTaskId` write one (`test_task.py`,
`tst_bound.qml`).

**Using it:**

- **Given when a task's chat opens** (C, Ctrl+Enter, on the dashboard), the
  place its space will be: written on its line, on any day, once. A task
  with an id is found by it first when the page edits its line.
- **The key** (`lifespan.key_of`) is the id's, `^tX`, for everything filed
  by a box's key: its conversation with the planner, the proposals about
  it, its silence clock. **It still answers to its words**
  (`lifespan.keys_of`, `plan.task_index`), so what was filed under them
  before is its own: the clock is carried over once; a proposal filed under
  the words still finds its box.
- **The conversation is joined, not copied.** The id's thread gets one turn
  of role `aka` naming the words' key (`plan.adopt_ids`, when the
  dashboard's proposals are read); reading the thread (`plan.thread`) merges
  the two in the order said and never shows the `aka`. A copy would not
  travel: a turn is known by its content in the logs (psync), so a copy
  under a new key is never logged. The `aka` turn is a turn like any other,
  the same on every machine (its time left empty), so it travels and is
  never doubled. A box whose words another box shares is left alone, so it
  never takes the other's conversation.
- **A proposal filed under an id this machine has not seen waits**, never
  moot: the note that carries the id may still be on its way, and a moot
  here would travel to every machine (as a deadline waits for its note).
- **The margin's record remembers the id** (`tid`, written with every
  answer and chat turn), so a block whose words changed anywhere, Obsidian
  too, finds its conversation by it — the agent (`block_record`) and the
  page (`recordHash`) alike. Rewordings made in the page were already
  followed (`Threads.js`).

`tests/test_task_ids.py` holds the rules. Not done: two lines carrying one
id (a line copied) — both answer to it, so their conversations would be
one; the check should tell them apart, and does not yet.

## One thing, one state, on one screen (2026-12-02)

The same box is often drawn in more than one place at once: its row on the
dashboard or the board, its card beside them, the sidebar's deadlines, a
step in its parent's card. Each used to work out "done" on its own, from
the task list, the store or the tick drawn this frame, and they drifted: a
box bound to a deadline, ticked on the dashboard with its card open, said
done on its row and open on its card until the next check, minutes later.

- **Every place asks the page.** `rowShut`, `rowDropped`, `rowLate`,
  `deadlineState` and `boxRow` (Page.qml) are the one answer: what was
  pressed this moment (`doneNow`) first, then the store (written at once,
  `Deadlines.ask`), then the line. No view reads `doneNow`, a deadline's
  `status` or a box's `done` itself; `tests/test_one_state.py` holds every
  view file to it, a new one included, and names the few that draw
  something else.
- **A box bound to a deadline is that deadline**: one key (`thingKey`,
  `d` + its number), so a tick on either shows on both.
- **A tick reaches its line at once, in any note.** A deadline's line in
  another day's note is written as a box's tick from the dashboard is
  (`editFile`), not left to the next check.
- **A card follows the list.** When the task list is read again, an open
  card is read again too, and a box closed since is still its card's (its
  steps, its block to chat on).

The live page test's `one_state` pass (`tests/page/run.py --only one_state`)
ticks a bound box and a step with the card open and checks the card in the
same frame.

## Moving a card on the board (2026-12-10)

Pedro asked to drag cards from one day to another on the board, "a
beautiful experience". A card is its line, so a move writes one thing:

| Dropped on | The line |
|---|---|
| another day | `⏳ <that day>`; words, box, project, `📅` and `^dN` untouched |
| Unplanned | its `⏳` taken off; a deadline is refused ("a deadline keeps its day") |
| a deadline's own due day | its `⏳` taken off: on that day it needs none |
| a day after a deadline is due | allowed, its `⏳` written; the column says "after it is due" |
| After the week | asks which day (the `t` field, the day after the week offered) |
| its own day, higher or lower | nothing: see below |

The line never moves between notes, and a closed card cannot be lifted.
Inside a day a card stays where it was put (Pedro's pick A over a day that
sorts itself). That order is not in any note: it is the page's own state,
`dayOrder` in page.json, by card (`Next.keyOf`: a deadline by its number, a
box by its note's day and words), on this machine only; days gone by drop
theirs. A card with no place kept goes below the ones that have one.

The keys do the same: `Shift+←/→` carry the card a day (from today, `←`
takes its day off), `Shift+↑/↓` (`Shift+K/J`) move it inside its day. A
carry made while Shift is held is one Ctrl+Z step; a drag is one step.

## Parked

- **A project as one continuous page:** every section of a project in one
  scroll, newest first, editable in place, each edit written to its day's
  note. It needs what this builds (writing another day's note while it is on
  screen, finding blocks by identity), so it comes after.
- **A sent block's identity in the layer** (rule 3's second half) — the
  agent's conversations are still keyed by a hash of the block's words, so
  an edit detaches them. For a task, the id above answers it (2026-12-01);
  prose blocks stay as they are.
