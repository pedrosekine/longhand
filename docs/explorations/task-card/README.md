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

## As built (slice 3: links, documents, series)

Decided by the student on 2026-12-01 (late), on top of "The card is the
agent's sandbox" above: what the agent makes stays readable in Files as
the agent's folder is today (read only), and every version is kept
("think of a great way to do this versioning").

- **Links.** The links on the task's line and on the lines under it show
  in the card, under its fields. `L` (or "a link" beside "a line under
  it") picks a note or a paper by a few letters of its name and writes
  `[[its name]]` on a line under the task; a web address is written as a
  link named by its site. Enter on a link opens it.
- **Documents: the task's shelf** (`agent/shelf.py`). In a card's chat
  the agent may make documents without asking (`"documents"` in its
  answer; `chat --card`). Local code writes them, and only into
  `agents/longhand/tasks/t-<the task's id>/` or its series' folder; a name
  that is a path is still only a name. The answer says "◇ made …" with a
  click to read it. They are plain markdown files.
- **Series.** Tasks of one project whose words differ only by one number
  alone ("Reflective Research Diary 3") are a series. What is made "for
  the series" is on the card of every one of them
  (`tasks/s-<project>-<name>/`), and so are the links the earlier ones
  were given, and the earlier ones themselves. A task the agent may not
  see (private, or before its horizon) gives nothing to a series.
- **Versions.** Every version is kept whole
  (`.history/<name>/0001.md …` and a log of one line a version: when,
  who, the words that asked for it, lines added and taken out). Going
  back to a version makes a new one, so nothing after it is lost and
  going back can be taken back. A change made by hand in Obsidian is kept
  as a version of the student's before the agent writes over it. The same
  words again make no version. Taking a document off the shelf keeps its
  history. In the card: Enter on a document reads it, `←` `→` its
  versions, `R` back to the one shown, `Del` off the shelf, Esc the card
  (how it is drawn was redone the next day: "The document as a file").
- **No prompt file changed.** How a document is made is said in the
  card's own payload, so no other chat is told and none can make one: an
  answer outside a card that tries is told "only made in a task's card".
  Tried once with a real model (Opus 5.5, a throwaway vault): asked for
  last semester's template, it searched, found none in the folders
  switched on and said so, making nothing up; with the old template
  attached (`@`) it made the series' template, the sections kept, the
  header for this semester from today's note.

![a document read in the card](built-card-document.png)
![an earlier version of it](built-card-version.png)

## The review pass (2026-12-01, night)

The student asked for the work to be reviewed and polished without being
asked again. A second reader went through the branch for defects; fifteen
were found and fixed, each with a test where one could hold it:

- **Words carried from today's chat** go only into the card they were
  meant for, and come back to today's box when that card is left before
  they are sent (they could be sent later, unasked, in another task's).
- **The card is over everything.** A key that takes the keys elsewhere
  (`Ctrl+1`, `Ctrl+2`, `Ctrl+3`, `Ctrl+O`, back and forward, What's new)
  leaves the card first; they went to rows under the dark, where Space
  ticked one unseen. Esc and Enter end an open field wherever the keys
  are; coming back from the keys sheet puts them on the card.
- **A card stays its task's when it is ticked**, with its documents and
  its chat (it went empty).
- **A line under the task** says "written" only when it was, keeps the
  words in the field when it was not, and is indented as the note is
  (tabs where the note uses tabs).
- **A link** is followed only when it leads somewhere: the card is not
  left for "no such note".
- **The card names its task to the runner** (`chat --card <id>`): a box
  under a bullet, or the second box of a block, has its own shelf.
- **The agent can read its own documents** when they are too long to
  travel with every message.
- **The shelf:** names alike but for their case are one document (a Mac's
  disk holds them as one file); a name Windows keeps for itself is not
  used; other line ends are not "changed by hand"; a file the sync set
  aside is not a document; a damaged log is versions without their facts,
  never a card that will not open.
- Smaller: the title follows a rename at once; a document's headings are
  drawn two steps smaller; Backspace takes a document off the shelf where
  there is no Del; two files of one name are linked with their folder.

Known and left: two machines changing one document while both are
offline give two files with one version number, and the sync keeps one
aside (nothing is lost, the second is not listed).

**Not built yet:**

- A due date on a line bound as a deadline (`^dN`) is not changed from the
  card: its date is the store's too, with rules of its own
  (`docs/tasks.md`). `D` says so and where to change it.
- Project and "takes" are shown, not changed (`m` is not built).
- The agent's steps (◇) and "what happened".
- Putting a document into a note of yours in one step (into today's, or
  under the task): today `Ctrl+C` copies it whole and you paste it.
- An eval case for making a document (it was tried by hand, above).
- The card from a task's line in the note: `Ctrl+Enter` there still
  answers in the margin. It needs the card to open over the note (it
  opens over the dashboard now), and a decision on what becomes of the
  margin's answer to a box.
- The agent saying by itself, in today's chat, that a question belongs in
  a task's card: that changes its prompt, so it goes through the evals.
- The larger and smaller sizes: one size for now.

## The document as a file (2026-12-02, the student, on his first try)

He asked the agent, in a diary's card, to "attach a template to the task
card so I don't have to keep on asking you every time", and read what it
made. Three things were wrong: "it looks like a task when it should look
like a file", "I cannot select nor copy the text in the file", and "the
rich editing is not following the theme of the rest of the app". The
document was a column of Qt's own markdown inside the task's card: the
task's box and words over it, the task's fields beside it.

- **The card is that file while it is open.** Its name stands where the
  task's words were, with a sheet for its mark where the box was; under
  it the way back to the task (a click, or Esc) and whose it is ("the
  agent's, to read", "for every “Reflective Research Diary”"). The
  task's fields give their place to its versions, the newest first, each
  with when, whose, the words that asked for it and the lines it added
  and took out; a click reads one. Under them, what can be done with it,
  each with its key (copy it whole, back to this version, off the shelf),
  and where the file is in the vault.
- **Its words are drawn by the note's own editor**, read-only
  (`NoteEditor`, `readOnly`, the way the agent's files are read in the
  middle): the theme's headings, bullets, numbers, code, links, tables
  and pictures, at the chat's size. Made only while a document is open.
- **Selected and copied as in a note.** A drag, a double click, Shift and
  the arrows, `Ctrl+A`; `Ctrl+C` copies what is selected, and the whole
  document, as markdown, when nothing is (so a template is one key from
  the clipboard). The right button has the same in a menu. With the
  cursor in the words, the arrows move it; Del and Backspace do nothing
  there (off the shelf is asked from beside the words, or with the keys
  on the card).
- **In the card's own list** a document has the sheet for its mark, and
  the documents stand together under "Documents", the series' after the
  task's own: the series' template stood among the series' tasks, and
  read as one of them. A series is named as its tasks are written
  ("Reflective Research Diary", not in small letters).
- An earlier version says so in a line over its words, with the key that
  brings it back. With one version only, the foot does not offer `←` `→`.

## The agent's links (2026-12-03)

In the Critical Review's card he asked the agent to file the two papers
from Downloads and "annex the chosen paper here to this task". Filing
worked; linking could not, because the agent had no way to link anything,
and it said it would "once Longhand confirms" anyway. `L` failed as well:
Enter on a picked name threw (the picker's rows have `rel`, it read
`file`), so only a web address could be linked by hand. Both fixed. His
rule, asked: "the agent can act inside the card without my permission.
it's fine."

- **The agent links at once, in the card only.** `"links": [{"to", "scope"}]`
  in its answer: a file it may see (by its path, or its file's name when
  only one has it), a paper this same answer files, or a web address.
  Anything else is said back as left out, and the next message tells it
  so. Five an answer. Outside a card: "only added in a task's card". Like
  the documents, the contract travels in the card's payload only.
- **Kept on the shelf, not in the note** (`links.json` in the task's or
  the series' folder): his note holds his words, and the card shows both.
  Under Links his own come first, then the agent's, marked ◇ ("◇ every
  one" for the series'). The chat's turn says "◇ linked …".
- **Del takes the agent's off** (`shelf unlink`): only the link goes, never
  the file. On his own link Del says it is the note's and where its line is.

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
