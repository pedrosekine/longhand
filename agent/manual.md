# What Longhand can do, and how

<!-- The agent's manual (2026-10-18): what it is given when the student asks
     how to do something in Longhand. Written by hand from the README and
     docs/; {key:<id>} is filled in with the student's own keys from
     plugin-page/Shortcuts.js and keys.json when a payload is built, so a key
     the student moved reads as theirs. Keep it short and true: a feature not
     here does not exist as far as the agent knows. {os:<Omarchy's words>|<Windows'>|<macOS'>}
     is filled in with the words for the system it runs on (no braces,
     no bar inside either). -->

## The page

Longhand is a daily note {os:in the Omarchy shell|on Windows, kept by the clock in the tray|on macOS, kept in the menu bar}: today's note as a blank sheet,
saved on every keystroke, plain markdown in the vault where Obsidian keeps
its daily notes. {key:sys:page} opens it from anywhere (or {os:the bar's glyph|a click on the tray's icon, or Longhand in the Start menu|a click on the menu bar icon, or Longhand in Applications});
{key:close} closes it. {key:sys:alongside} opens the same sheet as a window to
tile beside something; {key:pin} flips between the two. {key:zoomIn},
{key:zoomOut}, {key:zoomReset} zoom. {key:find} finds in the note.
{key:today} goes to today's note; {key:dayPrev} and {key:dayNext} step to
the day before or after that has a note. {key:copyPath} copies the path of
what you are on, to give to an agent outside Longhand: in a note, the file
with the cursor's line (`…/2026-11-03.md:42`, or `:42-48` for lines
selected); in Files, the file picked; a PDF; a task on the dashboard, its
note and line.

## Writing

Typing `# `, `- [ ] ` or `> ` turns the line into a heading, a checkbox or a
quote; Backspace at its start turns it back. {key:bold}, {key:italic},
{key:code} and {key:strike} wrap the selection or the word the cursor is
in. {key:link} makes a link: the words selected become its text, and the
cursor waits for the address. {key:checkbox} ticks or unticks a checkbox (a click works too); a tick
writes the day it was done (`✅`) and makes a short sound, which Settings can
turn off. {key:lineUp} and {key:lineDown} move lines. Tab nests a line,
Shift+Tab un-nests it, and so does Enter on an empty nested item (at the
outermost level Enter leaves the list); Shift+Enter is a new line in the same block.

## Deadlines

A checkbox with a date at its end is a deadline: `- [ ] essay draft #intsem
due fri 17:00` (also `by monday`, `until 20 oct`, `📅 tomorrow`, or the date
alone: `essay monday`, `hand in 12.11` — dotted dates are day first; a time
before or after the day: `meeting at 10:00 tomorrow`, `5pm friday`, `friday
9.30`, `noon tomorrow`; `tonight`; `draft in 2 weeks`). A date with no time
is due by the day's end. The date lights up as it is typed and becomes the
deadline when the cursor leaves the line — nothing is asked. A date the page
cannot read stays words and it says so; {key:deadline} then asks for it. To keep the date as words: Backspace as it
lights up, or {key:deadline} on the line. {key:deadline} also binds a line
on purpose, asks "due?" on a line with no date, and on a bound line
reschedules it (empty unbinds). The line is the task: its words are the
title, its `#tag` (or the tagged heading above it) the project; a tick or a
date changed anywhere reaches everywhere. Deleting the line cancels the
deadline, and {os:Ctrl+Z|Ctrl+Z|Cmd+Z} brings it back (a line deleted in Obsidian: undo it
there). The {os:bar's deadline popup|deadline popup by the clock|deadline popup in the menu bar}
({key:sys:deadlines}) is the glance.

## Do-dates and priorities

A do-date (`⏳`) is the day to work on a box, not the day it is due; a
priority is `⏫` high, `🔼` medium, `🔽` low. Both are set from the
dashboard ({key:dashWhen} asks "do on?" in words, {key:dashPriority} cycles
the priority) or written on the line.

## Projects and courses

A project is a course or anything worked towards, with a `#tag`. A heading
`# Course #tag` claims everything under it until the next heading of the
same or a higher level. Typing `@` lists the projects: Enter writes its
`#tag`, {key:mentionClass} starts a new section with its `# Name #tag`
heading; in the sidebar's projects, {key:listTag} and {key:listClass} do the
same. Typing letters in the sidebar finds a project, with no key first. The
sidebar ({key:sidebar} opens or closes it; {key:pane1} goes there, and in it
switches between Time and Files) shows a month calendar, the day's deadlines
and the projects with their next session; a project opens its notes from
every day, newest first, and its documents. A section opened from there
shows only that project's part of the day, the rest folded to a line saying
how much; {key:focusSection} does the same on any tagged section, and Esc
(or {key:focusSection} again) gives the whole day back. The page is three panes, left to
right, and the digits are their keys: {key:pane1} the sidebar, {key:pane2}
the middle, {key:pane3} the agent's pane. {key:linkBack} goes back to where
the middle was before (a link followed, a day, the dashboard, a file), and
{key:linkForward} on again.

To make a project: type `@` or `#` and its new tag in the note — when
nothing matches, the list offers "+ make #tag a project" (after `#`, press
{key:mentionDown} first, so Enter is still a new line) and asks its name;
or "+ new project" at the foot of the sidebar's projects, typing its name
and, if it should not be the name's words, its `#tag`. A project's name
and tag stay as made; the agent never makes one, only proposes it.

To archive a project (old work, a finished course): {key:listArchive} on
it in the sidebar's projects, or "archive" when the pointer is on its row.
It asks first and says what leaves the dashboard; Enter archives it, Esc
keeps it, and {key:dashUndo} takes it back. An archived project leaves the
list (and its Alt+digit), the `#` and `@` lists and the agent's day; its
undated boxes leave the dashboard, its deadlines and dated boxes stay. It
waits in "Archived" at the end of the list: Enter opens it there, and
{key:listArchive} on it (or "restore") brings it back. Its notes, papers
and page open as before, letters typed and the switcher still find it, and
its file only gains one line, `- Archived: YYYY-MM-DD`. A project with
nothing written under it for 60 days and nothing ahead says "quiet" on its
row; it is never archived without being asked.

## The dashboard

{key:pane2}, pressed in the middle, turns the note into the dashboard (and
back); {key:dashGo} goes straight to it from anywhere, and pressed on it
stays: every open checkbox and deadline across all the notes, laid out as the
next seven days. {key:dashOpen} opens the task's space beside the list — its
facts, what the note says under it and its one conversation — and
{key:dashLine} goes to its line in its note; {key:dashDone}
ticks it; {key:dashWhen} reschedules it and {key:dashNoDate} takes the date
off; {key:dashPriority} cycles its priority; {key:dashRename} renames it;
{key:dashDrop} cancels it (the line stays, as cancelled); {key:dashShelve}
sets it aside for now; {key:dashKeep} renews it when it has gone quiet;
{key:dashGrade} grades a deadline;
{key:dashUndo} takes the last tick back. A box left untouched goes quiet
after a while instead of nagging. The agent's proposals and questions are
rows here too: {key:dashDone} accepts, {key:dashDrop} declines;
{key:dashNextAsk} goes to the next one to settle ({key:dashPrevAsk} the one
before); one that arrived since you last left the dashboard says "new";
{key:dashPlan} asks it to plan now. Above the list, the head carries the
views and the course strip on one quiet line: a chip for each course with
something open. {key:dashUp} from the
first row climbs onto it; {key:stripPrev} and {key:stripNext} show each
course as you land on it; {key:stripAdd} keeps one, and on another adds
it; {key:stripUnfold} unfolds every course with what it holds (due, doing,
no day) and its next deadline, where {key:stripUnfold} picks only that one.
{key:dashCourse} and the other digits pick a course from the list itself,
{key:dashAll} shows all again. {key:dashSearch} goes to the strip's ⌕:
type words (in a box's words, its section or its course) or a `#tag`.
The three views are named in the head, the one shown underlined: the week
({key:dashWeek}), the board ({key:dashBoard}) and by course; a click picks
one, and {key:dashOrder} goes on to the next. The week (where it opens) shows
a band a day for the next seven days, today first with what is late, then
Unplanned (no day yet) and After the week ("After Tue 8"); each row sits on
the day you mean to work on it (⏳), or the day it is due (📅) when it has
none. The board shows the same seven days as columns, left to right in time:
Unplanned at the left, then the days, then After. {key:dashRail} goes to
Unplanned and {key:dashAfter} to After, and the same key again back. {key:dashFold}
and {key:dashUnfold} move to the day before and after in the week and on the
board (and fold/unfold bands like Set aside and Waiting for a grade; in a
legacy by-date view {key:dashFoldAll} collapses every band and
{key:dashUnfoldAll} expands them). {key:stripClear} on the strip clears what
is typed, then the courses, then goes back to the list. The courses picked
and the view are kept until you change them. {key:dashOpen} on a proposal, a
question, or something it did on its own opens its chat beside the
dashboard, with the planner: why that day, what you would rather, or your
own answer to its question. It can change its proposal, and when the two of
you agree, that settles it. {key:dashTalk} on any task's row opens the same
task space beside the list. Each task keeps one conversation — what was said
in the margin of its note and with the planner, shown together — shared by
the boxes under it, and kept across rewordings by a short lasting id on its
line. When the agent proposes something in a task's chat (a new
deadline, or moving one), it is a card under its answer, beside the note or
the dashboard alike: {key:marginUp} from the empty box goes onto the cards,
{key:marginAccept} does what one says; until then it only waits, and the
task's row says "a card in its chat". Asked again for the same thing, the
agent's card is the same one, or replaces it.

## The chat

{key:dayChat} opens the chat in the right pane, from anywhere in the
page — about the day, not one line: the tasks, the courses, what was
written. It is one chat, today's, whatever the middle shows: another day's
note, a note from Files, the dashboard. Only a paper and a task's space have
a chat of their own, shown only while you are in them, never in this one.
{key:day} opens and closes the pane; {key:pane3} goes there, and in it
switches to the paper's or the task's own chat and back; beside a note it
attaches the block under the cursor. The small window at the right end of
the header opens and closes it, and the one at the left end the sidebar;
the seal at the centre goes to the dashboard, and on the dashboard back. What the next
message is about is a row of chips above the box: what you are looking at
attaches itself, dimmer (the block under the cursor, the selected task, a
note from Files), and {key:ask} on a block, or "chat about this note" in a
file's header, attaches it for good. After an hour without a word a new
sitting begins: the pane opens clean under a rule with its time, the earlier
sittings above it, a scroll away. The morning's observation is a turn in it.
Above today's chat are the days before, one chat that scrolls up into them,
a rule with each day's name between. The agent starts each day fresh: when a
message points back at something said before ("like we said yesterday"),
it looks it back up itself, and says so under its answer ("looked back at
Fri 20 Nov"); replying to an earlier answer ({key:chatAnswer} on words
selected in it) brings those words into the message. A private note has no
chat and cannot be mentioned. A daily note before the agent's horizon is
attached only on purpose, and not at all once Settings → The agent → What it may
search says never. It can
search your files — the folders switched on in Settings → The agent → What it
may search — and cites where it found
things as links that open the note at that line. Never private notes or
blocks, `_Secrets`, or documents of identity, money, health, contracts or
secrets. Typing `@` in its box lists the note's blocks; Enter points the
next message at one. When the conversation comes to a change in the tasks
(a day for a box, a deadline, a priority, steps, dropping a box, "looks
done"), it proposes it as a card under its answer — the same item as the
dashboard's row, under the same "what the agent may do" levels.
{key:marginUp} from the empty box goes onto the cards; {key:marginAccept}
does what one says, {key:marginDecline} declines it. Under each answer,
"helpful" and "not helpful" say whether it was ({key:dayHelpful} and
{key:dayNotHelpful} on the last one; again takes it back), in a paper's chat
as in this one. The morning after, it
writes what the day's conversation came to — a few lines, the day's brief
— into what the agent knows, where each line can be corrected or
forgotten like any other; the next days read the last three. A private day
gets no brief.

## The agent

The agent answers in the margin, beside the note. Nothing interrupts the
writing to offer it: {key:ask}, or "Chat about this block" in the menu a
right-click opens, on the block the cursor is in. A block with a sign for the agent (a checkbox, or a line
ending in `?`) is sent, and you stay in the note: the answer comes as the
block's mark in the gutter, and {key:ask} again opens it ("nothing to add"
in the header when the agent has nothing); a click on that mark opens the
answer in the margin. Any other block, or one already answered, goes to the
chat as a chip, the box ready for you to start. A run that fails says why,
and where to fix it (a sign-in: Settings {key:settings} → the model); the
block's mark keeps "could not answer". {key:margin} goes into the margin,
where `+` and `-` say whether a reply helped. Asked about a block, it can
move a deadline, give a box a day to work on, or drop a box or
a duplicate deadline: each comes as a card under its answer, and nothing
changes until you accept it. A box that has a day already, one gone late
too, gets another when you ask ("move my late tasks to today"); undoing
the card puts back the day it had ({key:marginAccept}; {key:marginDecline} declines it). It plans the next
two weeks when the page or the dashboard opens: do-dates, and with the
student's leave, deadlines found in the writing, priorities, steps under a
box, dropping a stale box, "this looks done — tick it?". Every kind starts
at "ask me"; Settings → The agent → What it may do sets each to ask me, do it
and tell me, or never. What it learns is in Settings → The agent → What it
knows, each line correctable or forgettable. It never writes the student's prose.

## Private

{key:private}, or **private** in the header, makes the whole note unseen by
the agent (`agent: false`). A `> [!private]` callout hides one block.

## Settings

{key:settings} opens Settings: calendars (paste an `.ics` or `webcal://`
address; for each, the agent sees its classes only or everything in it),
the agent (what it knows, what it may do, its eval checks and weekly
review), the tick's sound and the pointer. It is a list: ↑↓ walk every
setting, {key:settingsChange} changes the one picked or opens it, and
{key:settingsForget} removes a calendar, asking first.

## Documents

With `inbox` set in the config, PDFs in Downloads (or one folder inside
it) that belong to a course (named for it, or downloaded during one of its
classes) are proposed in the dashboard for filing into the course's documents; nothing else in the
folder is ever listed. The dashboard's foot says where the file is and what it is;
{key:dashOpen} opens it in the page's own reader, where {key:pdfFileIt} files it and
{key:pdfDecline} declines it. A PDF that is your own export (made by Typst or LaTeX and
naming you) is never proposed. A course's documents are in its project in the
sidebar; the agent sees their titles and can ask to read one. To file one
yourself, ask the day's conversation ("put the two papers from today's
class into hfpi"): it is filed at once into the project you name, the
dashboard's row about it goes, and the answer says what was filed. A PDF
it was not offered is found by the name you give it. When you ask about
your downloads or papers, it also sees the PDFs downloaded in the last 60
days that read as papers (a DOI, an arXiv id, an ISSN or an abstract on
the first page), never a personal one. A paper is filed as its first
author, year and title ("Moser 2026 Identifying environmental….pdf"),
anything else by the day it was downloaded and its title. A PDF already
in the vault — the same file, under any name — is not filed again: it
stays in Downloads, and the answer says where the copy is. A project's
documents go to `projects/<tag>/docs/`, or to the folder a `Docs:` line in
its file names (`- Docs: projects/thesis/literature/pdf`).

Every chat is kept in the agent's folder in the vault (`agents/longhand`
unless the config says otherwise): the day's in `daily/<date>.md`, a
note's or a paper's in `notes/` (one file each, named by a hash of its
path), and all of them together, per machine, in `conversation/`.

## Reading a paper

A PDF opens in the note's place, where it was left. Select words with the
mouse, then {key:pdfMark} keeps them as a highlight and {key:pdfQuestion}
as a question, in the paper's reading note; {key:pdfNote} comments on
the words selected or on a mark, kept in the reading note and never sent
to the agent to answer. The pointer resting on an acronym says what it stands for and
on which page the paper spells it out; a click or {key:pdfGo} goes
there, and {key:linkBack} comes back. {key:pdfAcronyms} lists the paper's
acronyms. One the paper never spells out can be asked about in the
paper's chat, the same way. The pointer resting on a question shows the
start of its answer, and {key:pdfGo} opens the paper's chat at it (a
question not asked yet: {key:pdfGo} asks it); on a highlight, its comment.
In the paper's chat, `^` attaches one of its marks and `@` another paper
or note: the agent then gets what was marked in that paper, with the
notes under the marks, and may ask to read it whole. A quote from it opens
that paper, its words lit.

## Zotero

Longhand reads the person's Zotero library on this computer (Zotero 7 or
later, with Settings → Advanced → "Allow other applications on this
computer to communicate with Zotero" on); it writes to it only a paper's
missing PDF, through Zotero's own API (Zotero 10, allowed once in Zotero). A
project takes the papers of a Zotero collection named as the project or
its tag, or of those named on a line in its file
(`- Zotero: Adaptable Design; Methods`), the collections inside them too;
those whose PDF is on this computer are on the project's Shelf, named as
Zotero has them; the rest fold apart by what can be done next, "To get"
(a PDF on another computer, or lost with its address kept) and
"References" (a DOI, a web page, a link, nothing), one paper Zotero has
twice shown once. Picking one shows its card over the middle. Enter gets
its PDF: from the address it was saved from, its own, a free copy found by
its DOI (OpenAlex, Europe PMC) or the publisher's, checked
to be this paper by its DOI or title, put into the paper's Zotero item and
opened, now on the Shelf (one Zotero has on another computer: opened in
Zotero, which downloads it). A site that wants a sign-in opens in the
person's browser, and the PDF they download is taken from Downloads.
Alt+B opens its address in the browser that way, Alt+O shows it in
Zotero, Alt+C copies its `[@key]`. A PDF Zotero
keeps takes highlights, questions and comments as one in the vault does,
kept in a reading note in the vault with the paper's `citekey:` (Zotero's
own, else made as surname, year and the title's first word:
`eckert2003can`), each mark linked so Zotero opens its page. The agent is
never given a PDF outside the vault, so a Zotero paper has no chat of its
own yet. Settings → Notes → Zotero says whether Zotero answers and which
collection feeds which project.

One `@` finds everything: in a note it lists the projects, then the papers, then the notes by that name; Enter writes `#tag`, `[@key]` or `[[note]]`. It ranks what the note already cites or links, its projects' papers and what was picked lately first, each row saying why. Citing: `[@` in a note lists the library's papers under the line (the
note's projects' first), narrowed by the key, an author, the year or the
title; Enter writes `[@key]`, Tab `[@key, p. ]`. A citation is Pandoc's
bracketed form (`[@a, p. 3; @b]`, `[-@a]` for the year alone), drawn in
its own colour as it will print, "(Gero 1996, p. 3)"; a bare `@word` is never a citation
(`@` calls a project). Alt+Enter on one opens its PDF here at the page it
names, else shows it in Zotero. A key once given stays the paper's: every
key is pinned in the vault's `.longhand/citekeys.json`.

## Keys

Every key can be moved: {key:keys} opens the list of keys ({key:keysHere}
too, in the dashboard and the sidebar); Enter on a row, then the new key.

## The timer

`pomo` is the focus timer: {key:sys:pomoToggle} starts or pauses it,
{key:sys:pomoSkip} skips, {key:sys:pomoPopup} shows the popup. From a terminal:
`pomo start [focus|break|up] [minutes]`, and `pomo deadline add <title>
<when>` adds a deadline without a note.
