# Keys

<!-- Written by tools/keys_guide.py from plugin-page/Shortcuts.js and
     plugin-page/hyprkeys.py. Do not edit: change the keys there and run it. -->

Every key the page answers to, as it starts. Any of them can be moved in the page: `Ctrl+/` (or **keys** at the foot of the sidebar) opens the same list, Enter on a row and the new key moves it. The keys you move are kept in `~/.config/longhand/keys.json`; `python3 tools/keys_guide.py --mine` prints this guide with them.

Where a row has two keys, either works: the second is usually the one another app taught (Notion, Todoist, vim) or one a laptop reaches without Fn.

The keys that work **everywhere** (in a box you are typing in too) are the ones about the page itself and where you are in it: the zoom, these lists, the three panes and the page's shape. The panes are the digits, left to right: `Ctrl+1` the sidebar, `Ctrl+2` the middle, `Ctrl+3` the agent's pane. A side pane's digit opens it and, pressed in it, closes it; with Alt (`Ctrl+Alt+1`, `Ctrl+Alt+3`) it switches what the pane shows. `Ctrl+\` and `Ctrl+|` open and close the side ones from anywhere. In the sidebar Esc closes it, ← and Backspace go back inside it. How focus moves between them is in [navigation.md](navigation.md).

## The page

| | Keys | Works |
|---|---|---|
| Zoom in (or Ctrl+wheel up) | `Ctrl+=` · `Ctrl++` | everywhere |
| Zoom out (or Ctrl+wheel down) | `Ctrl+-` · `Ctrl+_` | everywhere |
| Zoom back to 100% | `Ctrl+0` | everywhere |
| Show these keys | `Ctrl+/` | everywhere |
| Show these keys (where nothing is typed) | `?` | in the dashboard, in the sidebar's lists, in the files, in the calendar, in a PDF, in a paper's marks (the agent's pane, beside a PDF), in the export, in the margin, in settings, in what the agent knows, in what the agent may do, in the folders the agent may search, in the check-in, in what's new |
| Settings (the page, notes, calendars, the agent, keys, updates) | `Ctrl+,` | everywhere |
| What's new in Longhand, and the update when one is out | `Ctrl+Shift+N` | everywhere |
| Quick switcher: projects, notes, papers and views (? searches all notes) | `Ctrl+O` | everywhere |
| Search across all notes (opens the switcher with ?) | `Ctrl+Shift+O` | everywhere |
| The sidebar's first, second… project, from anywhere | `Alt+1` · `Alt+2` · `Alt+3` · `Alt+4` · `Alt+5` · `Alt+6` · `Alt+7` · `Alt+8` · `Alt+9` | everywhere |
| The sidebar: go there, opening it; in it, close it | `Ctrl+1` | everywhere |
| The sidebar's other space, Time ↔ Files (opening it) | `Ctrl+Alt+1` | everywhere |
| The middle: go there; in it, the note ↔ the dashboard | `Ctrl+2` | everywhere |
| The dashboard, from anywhere (pressed on it, it stays) | `Ctrl+Alt+2` | everywhere |
| The agent's pane: go there, opening it; in it, close it | `Ctrl+3` | everywhere |
| The agent's pane: the day's chat ↔ a paper's or a task's own (beside a note: the block under the cursor attached), opening it | `Ctrl+Alt+3` | everywhere |
| The sidebar: open or close | `Ctrl+\` | everywhere |
| The agent's pane: open (on the day's chat) or close | `Ctrl+|` | everywhere |
| The open pane to the left | `Alt+←` | everywhere |
| The open pane to the right (in the note, with none: the chat, this block attached) | `Alt+→` | everywhere |
| The agent's pane: reading (the middle wide) ↔ discussing (the chat wide); each remembers where you left it | `Alt+Z` | everywhere |
| The agent's pane wider, about 100 px (a drag on its edge too) | `Alt+Shift+←` | everywhere |
| The agent's pane narrower, about 100 px | `Alt+Shift+→` | everywhere |
| On the overlay: keep it as a window. In the window: full screen and back | `F11` · `Ctrl+Alt+P` | everywhere |
| Copy the path of what you are on (in a note, with the line), to give to an agent | `Ctrl+Shift+C` | everywhere |
| Save now, and say so (the page also saves as you write) | `Ctrl+S` | everywhere |
| The menu a right-click opens, at the cursor, on the row, or on the words selected in an answer | `Shift+F10` · `Menu` | in the note, in the dashboard, in the chat's box |
| Close the overlay | `Esc` | in the note |
| Make the whole note private (the agent sees nothing) | `Ctrl+Shift+P` | in the note |
| Make the block private, or the blocks selected (again: not private) | `Ctrl+P` | in the note |
| Export: the section you are in, or the blocks selected, as PDF, Word or Overleaf | `Ctrl+Shift+E` | in the note |
| Only this project's part of the day: the section you are in (again: the whole day) | `Ctrl+Shift+F` | in the note |
| The tasks this day is for, written on any day: open the list, the keys on it (again: fold it) | `Ctrl+Shift+T` | in the note, in the day's tasks (For today, above the note) |
| The day's tasks: the one above | `↑` | in the day's tasks (For today, above the note) |
| The day's tasks: the one below | `↓` | in the day's tasks (For today, above the note) |
| The day's tasks: go to its line, on whatever day it was written | `Enter` | in the day's tasks (For today, above the note) |
| The day's tasks: back to the note, the list left open (any other key is the note's too) | `Esc` | in the day's tasks (For today, above the note) |
| In every list: ↑↓ or j k a row, Home and End the first and last, ? these keys | `↑` · `↓` · `j` · `k` · `Home` · `End` · `?` | |

## Writing

| | Keys | Works |
|---|---|---|
| Bold | `Ctrl+B` | in the note |
| Italic | `Ctrl+I` | in the note |
| Inline code | `` Ctrl+` `` · `Ctrl+E` | in the note |
| Strikethrough | `Ctrl+Shift+S` | in the note |
| Make a link (with words selected: they are its text) | `Ctrl+K` | in the note |
| Tick or untick a checkbox; on a line, a bullet or a number, make it one | `Ctrl+L` | in the note |
| Bind a checkbox's date, reschedule or unbind it (again in “due?”: the day to do it, ⏳) | `Ctrl+D` | in the note |
| Make the lit date the deadline and go on writing the line | `Tab` | while a box's date lights up as it is typed |
| Move the line (or the lines selected) up | `Alt+↑` | in the note |
| Move the line (or the lines selected) down | `Alt+↓` | in the note |
| Undo | `Ctrl+Z` | in the note |
| Redo | `Ctrl+Shift+Z` · `Ctrl+Y` | in the note |

## Moving through the note

| | Keys | Works |
|---|---|---|
| Start of the block (again: the block before) | `Ctrl+↑` | in the note |
| End of the block (again: the block after) | `Ctrl+↓` | in the note |
| Select to the block's start; with a selection, take the block above too | `Ctrl+Shift+↑` | in the note |
| Select to the block's end; with a selection, take the block below too | `Ctrl+Shift+↓` | in the note |
| Top of the note | `Ctrl+Home` | in the note |
| End of the note | `Ctrl+End` | in the note |
| Home: today's note, the keys in it (the side panes stay open) | `Ctrl+H` · `Alt+Home` | everywhere |
| The day before, with a note | `Alt+[` · `Ctrl+PgUp` | in the note, in the dashboard |
| The day after, with a note (and then today) | `Alt+]` · `Ctrl+PgDn` | in the note, in the dashboard |
| Find in the note (in find: select the words) | `Ctrl+F` | in the note, in find (the note's, or a PDF's) |
| Peek at the link or citation the cursor is in; again: open it in a tab (Ctrl+click too) | `Alt+Enter` | in the note |
| Open the link or citation the cursor is in, in a tab beside the note | `Alt+Shift+Enter` | in the note |
| Edit the citation at the cursor: written out, the cursor in it, until it leaves (Alt+click too) | `F2` | in the note, in a peek (the card under a citation or link) |
| Switch the citation at the cursor between (Gero 1996) and Gero (1996), in the text | `Shift+F2` | in the note, in a peek (the card under a citation or link) |
| Back: where the middle was before (a link, a day, the dashboard, a file) | `Ctrl+[` · `Ctrl+Alt+←` | everywhere |
| On again, after going back | `Ctrl+]` · `Ctrl+Alt+→` | everywhere |

## The agent

| | Keys | Works |
|---|---|---|
| Chat about this block (with a sign for the agent: it answers first; else the agent's pane, the block attached) | `Ctrl+Enter` | in the note |
| A reply waiting in this note (the header says “a reply”): open it | `Alt+R` | in the note |
| The agent's chat (beside a PDF: the paper's) | `Ctrl+Shift+Enter` | everywhere |
| In the agent's pane, on one of an answer's cards (↑ from the box): accept all the cards of that answer | `Shift+Enter` | in the margin |
| In the agent's pane, on one of an answer's cards: decline all the cards of that answer | `Shift+Del` | in the margin |
| In the agent's pane: its last answer was helpful (again: take it back) | `Alt+=` | in the chat's box |
| In the agent's pane: its last answer was not helpful (again: take it back) | `Alt+-` | in the chat's box |
| In the agent's pane: the question you asked before (the first time, your last); before the first, the earlier sessions unfold | `Alt+↑` | in the chat's box |
| In the agent's pane: the next question you asked; past the last, back to the foot | `Alt+↓` | in the chat's box |
| In the agent's pane: a screen of the conversation up | `PgUp` | in the chat's box |
| In the agent's pane: a screen of the conversation down | `PgDn` | in the chat's box |
| In the agent's pane: down to the latest turn | `Alt+End` | in the chat's box |
| In the agent's pane: copy its last answer, as written (markdown) | `Ctrl+Alt+C` | in the chat's box |

## @ a project

| | Keys | Works |
|---|---|---|
| Previous project | `↑` | while @ or # lists tags, or @ blocks, tasks, notes and papers in the day's box |
| Next project | `↓` | while @ or # lists tags, or @ blocks, tasks, notes and papers in the day's box |
| Write its #tag | `Enter` · `Tab` | while @ or # lists tags, or @ blocks, tasks, notes and papers in the day's box |
| New section (# Name #tag); on a paper, cite it in the text, Gero (1996) | `Shift+Enter` | while @ or # lists tags, or @ blocks, tasks, notes and papers in the day's box |
| Close the list | `Esc` | while @ or # lists tags, or @ blocks, tasks, notes and papers in the day's box |

## [@ a paper

| | Keys | Works |
|---|---|---|
| Previous paper | `↑` | while [@ lists the library's papers |
| Next paper | `↓` | while [@ lists the library's papers |
| Cite it, [@key] | `Enter` | while [@ lists the library's papers |
| Cite it and write its page, [@key, p. ] | `Tab` | while [@ lists the library's papers |
| Cite it in the text, @key: reads Gero (1996) | `Shift+Enter` | while [@ lists the library's papers |
| Close the list | `Esc` | while [@ lists the library's papers |

## Peek and beside

| | Keys | Works |
|---|---|---|
| Open it: a paper in a tab beside the note, a note here in the note's place (Back returns) | `Enter` | in a peek (the card under a citation or link) |
| Open it in a tab beside the note (Alt+Enter twice from the note) | `Alt+Enter` · `Shift+Enter` · `Alt+Shift+Enter` | in a peek (the card under a citation or link) |
| Scroll the card up | `↑` | in a peek (the card under a citation or link) |
| Scroll the card down | `↓` | in a peek (the card under a citation or link) |
| Close the card, the cursor where it was (typing closes it too) | `Esc` | in a peek (the card under a citation or link) |
| A note's tab: write in it (it swaps places with the note, which takes its tab) | `Enter` | in the sheet beside the note |
| Back to the note; the sheet stays open as its tab | `Esc` | in the sheet beside the note |
| Close this tab (Back opens it again) | `Ctrl+W` | in the sheet beside the note |
| The next tab, the keys in it (round to the note's) | `Ctrl+Tab` | everywhere |
| The tab before, the keys in it | `Ctrl+Shift+Tab` | everywhere |
| Scroll up (a note beside) | `↑` | in the sheet beside the note |
| Scroll down (a note beside) | `↓` | in the sheet beside the note |
| A screenful up (a note beside) | `PgUp` | in the sheet beside the note |
| A screenful down (a note beside) | `PgDn` | in the sheet beside the note |

## Find

| | Keys | Works |
|---|---|---|
| Next match | `Enter` · `↓` · `F3` | in find (the note's, or a PDF's) |
| Previous match | `Shift+Enter` · `↑` · `Shift+F3` | in find (the note's, or a PDF's) |
| Go to the match and close find | `Ctrl+Enter` | in find (the note's, or a PDF's) |
| Close find, on the match | `Esc` | in find (the note's, or a PDF's) |
| Close find, back where you were | `Shift+Esc` | in find (the note's, or a PDF's) |
| Find and replace in the note (in it: back to find) | `Ctrl+Alt+F` | in the note, in find (the note's, or a PDF's), in find's replace box (the note's) |
| Replace this match, and on to the next | `Enter` | in find's replace box (the note's) |
| Replace every match (one step to undo) | `Ctrl+Alt+Enter` | in find's replace box (the note's) |

## The switcher

| | Keys | Works |
|---|---|---|
| The match above | `↑` · `Shift+Tab` | in the switcher (Ctrl+O) |
| The match below | `↓` · `Tab` | in the switcher (Ctrl+O) |
| A screenful of matches up | `PgUp` | in the switcher (Ctrl+O) |
| A screenful of matches down | `PgDn` | in the switcher (Ctrl+O) |
| Open the picked item | `Enter` | in the switcher (Ctrl+O) |
| Open the project's page | `Shift+Enter` | in the switcher (Ctrl+O) |
| Close it, back where you were | `Esc` | in the switcher (Ctrl+O) |

## Dashboard

| | Keys | Works |
|---|---|---|
| Move up | `↑` · `k` | in the dashboard |
| Move down | `↓` · `j` | in the dashboard |
| First row | `Home` | in the dashboard |
| Last row | `End` | in the dashboard |
| A view of rows up | `PgUp` | in the dashboard |
| A view of rows down | `PgDn` | in the dashboard |
| The day before (in the week, on the board); elsewhere up to the row's band, and on a band, fold it | `←` · `h` | in the dashboard |
| The day after (in the week, on the board); elsewhere open a folded band, and on an open one, into it | `→` · `l` | in the dashboard |
| On the board: carry the task a day earlier (from today: no day). By date: collapse every band | `Shift+←` · `Shift+H` | in the dashboard |
| On the board: carry the task a day later. By date: expand every band | `Shift+→` · `Shift+L` | in the dashboard |
| On the board: carry the task up its day (it stays where you put it) | `Shift+↑` · `Shift+K` | in the dashboard |
| On the board: carry the task down its day | `Shift+↓` · `Shift+J` | in the dashboard |
| Open the task: its card over the page, with its dates, its priority, what the note says under it and its conversation; on what the agent proposes, asks or did, its chat | `Enter` | in the dashboard |
| Go to its line, in its note | `Shift+Enter` | in the dashboard, in a task's card |
| Done (again: not done); on the agent's proposal, accept (in a card: what the agent asks, when the keys are on it) | `Space` · `e` · `Ctrl+L` | in the dashboard, in a task's card |
| Do on: set the day you mean to work on it (⏳) | `t` · `Ctrl+D` | in the dashboard, in a task's card |
| Take its date off (the day to work on it) | `Shift+T` | in the dashboard, in a task's card |
| Every task shown whose day to work on it has gone by: to today (one Ctrl+Z takes them all back) | `Alt+T` | in the dashboard |
| Add a task: a box written into today's note (narrowed to one course, under it) | `q` | in the dashboard |
| Cycle its priority | `p` | in the dashboard, in a task's card |
| Rename it (its line's words) | `Ctrl+E` · `F2` | in the dashboard, in a task's card |
| Cancel it (the line stays, as cancelled); on the agent's proposal, decline | `Del` · `Backspace` | in the dashboard |
| Set aside: out of the list for now (again: back) | `s` | in the dashboard |
| Renew: its clock starts again | `r` | in the dashboard |
| Grade a deadline | `g` | in the dashboard |
| Ask the agent to plan now | `Ctrl+R` | in the dashboard |
| Next thing from the agent to settle (round again at the end) | `n` | in the dashboard |
| The one before it | `Shift+N` | in the dashboard |
| Follow the link in its line (a paper: open it where it was left); on the board, what the agent asks or proposes: see it whole beside it (Esc puts it away) | `Alt+Enter` | in the dashboard |
| Chat about it (its card opens, the keys in its chat) | `c` · `Ctrl+Enter` | in the dashboard, in a task's card |
| Into the card's chat | `Tab` | in a task's card |
| In a task's card: from its chat back to its keys (onto what the agent asks first) | `Shift+Tab` | in the chat's box |
| Down the card: what the agent asks, its cards in the chat, the chat box; on the right, the next field | `↓` · `j` | in a task's card |
| Up the card (from the start of its chat box too); on the right, the field before | `↑` · `k` | in a task's card |
| From the fields over to what the agent asks, or the chat | `←` | in a task's card |
| Over to the fields | `→` | in a task's card |
| Change the field the keys are on | `Enter` | in a task's card |
| Due: the day it is owed (📅) | `d` | in a task's card |
| Take its due date off | `Shift+D` | in a task's card |
| Write a line under the task, in its note | `n` | in a task's card |
| Link a note or a paper under the task, picked by its name | `l` | in a task's card |
| Take a link the agent added (◇) off the card; on what the agent asks, decline it | `Del` · `Backspace` | in a task's card |
| The version before | `←` · `h` | in a document of a task's card |
| The version after | `→` · `l` | in a document of a task's card |
| Back to the version shown, as a new version (nothing after it is lost) | `r` | in a document of a task's card |
| Off the shelf (its versions are kept) | `Del` · `Backspace` | in a document of a task's card |
| Copy the words selected in it, or the whole document (as markdown) | `Ctrl+C` | in a document of a task's card |
| Scroll down | `↓` · `j` | in a document of a task's card |
| Scroll up | `↑` · `k` | in a document of a task's card |
| In today's chat, one task attached: its card, what you wrote sent there | `Ctrl+Enter` | in the chat's box |
| Export its section, named after it (it stays open) | `Ctrl+Shift+E` | in the dashboard |
| Take back the last change made here (it says which); in the sidebar, a deadline ticked or a project archived | `Ctrl+Z` | in the dashboard, in a task's card, in the sidebar's lists |
| Clear the search; then back to the note | `Esc` | in the dashboard |
| How Longhand feels this week: the one-minute check-in | `f` | in the dashboard |
| Search the list: the strip's ⌕, typing (words, or a #tag) | `/` · `Ctrl+F` | in the dashboard, on the dashboard's course strip |
| The course strip, on the course picked | `#` | in the dashboard |
| Only that course: the strip's first, second… (0: all) | `1` · `2` · `3` · `4` · `5` · `6` · `7` · `8` · `9` | in the dashboard, on the dashboard's course strip |
| Every course again | `0` | in the dashboard, on the dashboard's course strip |
| The week: a band a day | `w` | in the dashboard, on the dashboard's course strip |
| The board: a column a day | `b` | in the dashboard, on the dashboard's course strip |
| The next view: the week, the board, by course | `o` | in the dashboard, on the dashboard's course strip |
| Unplanned: to the tasks with no day, again back (beside a pane, on the board, it shows them there; from a card of today's chat, shows or hides them) | `u` | in the dashboard, in the margin |
| After the week: to the tasks past the seven days, again back | `a` | in the dashboard |
| The chip before (its course shown at once, until Space keeps one) | `←` | on the dashboard's course strip |
| The chip after | `→` | on the dashboard's course strip |
| Keep this course, so the next Space adds another (again: take it out) | `Space` | on the dashboard's course strip |
| Unfold the strip: every course with what it holds; in it, only this one | `Enter` | on the dashboard's course strip |
| Unfolded: the row above | `↑` | on the dashboard's course strip |
| Down to the list; unfolded: the row below | `↓` | on the dashboard's course strip |
| Clear what is typed, then the courses; then back to the list (unfolded: fold) | `Esc` | on the dashboard's course strip |

## Calendar

| | Keys | Works |
|---|---|---|
| Previous day | `←` | in the calendar |
| Next day | `→` | in the calendar |
| A week back | `↑` | in the calendar |
| A week on | `↓` | in the calendar |
| A month back | `Ctrl+←` · `PgUp` | in the calendar |
| A month on | `Ctrl+→` · `PgDn` | in the calendar |
| Today | `Home` | in the calendar |
| Open the day here | `Enter` | in the calendar |
| Down into the lists under it: the day's deadlines, the papers read that day, the projects | `Tab` | in the calendar |
| Straight to the projects | `Shift+Tab` | in the calendar |
| Close the sidebar (back where you were; letters being typed stop first, and a Zotero paper's PDF being got on its card is stopped first) | `Esc` | in the calendar, in the sidebar's lists |

## Deadlines, projects and sections in the sidebar

| | Keys | Works |
|---|---|---|
| Move up (at a list's top, on into the list above) | `↑` | in the sidebar's lists |
| Move down (at a list's end, on into the list below) | `↓` | in the sidebar's lists |
| The first row under the calendar (inside a project: its first) | `Home` | in the sidebar's lists |
| The last project (inside one: its last row) | `End` | in the sidebar's lists |
| Inside a project: a screenful up | `PgUp` | in the sidebar's lists |
| Inside a project: a screenful down | `PgDn` | in the sidebar's lists |
| Open it in a tab, the note kept (Ctrl+click, middle click) | `Alt+Enter` | in the sidebar's lists, in the calendar, in the files, in the switcher (Ctrl+O) |
| Open it (a deadline: go to its line; a fold: open or close it) | `Enter` | in the sidebar's lists |
| A deadline: done (again: not done) | `Space` · `Ctrl+L` | in the sidebar's lists |
| Into a project's notes (inside one: open a fold) | `→` | in the sidebar's lists |
| A project: a new section for it in today's note (# Name #tag) | `Shift+Enter` | in the sidebar's lists |
| The project's page: its papers, files, notes and deadlines in one scroll (on a project, or inside one) | `Alt+P` | in the sidebar's lists |
| The project's week: what was done, written and read, what is coming, what to ask (on a project, or inside one) | `Alt+W` | in the sidebar's lists |
| Inside a project, a Zotero paper: show it in Zotero | `Alt+O` | in the sidebar's lists |
| Inside a project, a Zotero paper with no PDF here: open the article's page in the browser (its DOI), and take its PDF from Downloads | `Alt+B` | in the sidebar's lists |
| Inside a project: get every PDF of To get into Zotero at once (those that need your browser wait for Enter) | `Alt+A` | in the sidebar's lists |
| Inside a project: add the paper whose DOI or link you copied to its Zotero collection, and get its PDF (on its card, once one is in: another) | `Alt+N` | in the sidebar's lists |
| Inside a project, a Zotero paper: search Google Scholar for its title, and take its PDF from Downloads | `Alt+G` | in the sidebar's lists |
| Inside a project, a Zotero paper: copy its title | `Alt+T` | in the sidebar's lists |
| Inside a project, a Zotero paper: copy its DOI | `Alt+D` | in the sidebar's lists |
| Inside a project, a Zotero paper: copy its citation, [@key] | `Alt+C` | in the sidebar's lists |
| A project: put its #tag at the cursor | `Ctrl+Enter` | in the sidebar's lists |
| A project: archive it, asking first (on an archived one: back to current) | `Del` | in the sidebar's lists |
| Skip to the next list (after the projects: the calendar) | `Tab` | in the sidebar's lists |
| Skip to the list before (before the first: the calendar) | `Shift+Tab` | in the sidebar's lists |
| Back out of the lists, to the calendar (inside a project: out of it; ← on an open fold closes it) | `←` · `Backspace` | in the sidebar's lists |
| Find a project: type its letters (th picks #thesis), Enter its notes, Shift+Enter a section, Ctrl+Enter its tag (↑↓ the other matches, Esc stops) | `#` | in the calendar, in the sidebar's lists |

## Files in the sidebar

| | Keys | Works |
|---|---|---|
| Move up | `↑` · `k` | in the files |
| Move down | `↓` · `j` | in the files |
| Open the file here (a folder: open or fold it) | `Enter` | in the files |
| Open the folder (open: into it) | `→` · `l` | in the files |
| Fold the folder (folded: up to the one it is in) | `←` · `h` | in the files |
| Filter by name | `/` · `Ctrl+F` | in the files |
| Clear the filter; else close the sidebar | `Esc` | in the files |

## A PDF

| | Keys | Works |
|---|---|---|
| Scroll down | `↓` · `j` | in a PDF |
| Scroll up | `↑` · `k` | in a PDF |
| Sideways, when sized up past the fit (or on a page wider than the others) | `←` · `h` | in a PDF |
| Sideways the other way | `→` · `l` | in a PDF |
| The next page; a page taller than the view, a view at a time | `PgDn` · `Space` | in a PDF |
| The page before (a view, on a tall page) | `PgUp` · `Shift+Space` | in a PDF |
| The first page | `Home` | in a PDF |
| The last page | `End` | in a PDF |
| Jump to a page number | `g` | in a PDF |
| Larger (or Ctrl+wheel up, or a pinch) | `+` · `=` | in a PDF |
| Smaller (or Ctrl+wheel down, or a pinch) | `-` | in a PDF |
| Fit again; fitted, switch between its text and the whole page | `0` | in a PDF |
| Find in it, every place listed (Enter: next, Shift+Enter: before) | `Ctrl+F` · `/` | in a PDF |
| Open it in its own application | `o` | in a PDF |
| Open the paper's reading note, its marks and comments written out (the back key returns) | `n` | in a PDF |
| Dark pages: the paper in the theme's colours (again: as printed); kept for this paper | `i` | in a PDF |
| A scan: read its words (OCR), into a copy that takes its place; the scan is not written | `r` | in a PDF |
| Highlight the words selected; on a mark clicked, make it a highlight | `f` · `m` | in a PDF |
| Mark the words selected as a question; on a mark clicked, make it one | `q` | in a PDF |
| Comment: on the words selected (kept as a highlight), else on the mark clicked or the last one made; kept in the reading note, never sent to the agent to answer | `c` | in a PDF |
| Remove the mark clicked, and its comment | `x` · `Del` · `Backspace` | in a PDF |
| Bring back the mark just removed, with its comment and name | `u` · `Ctrl+Z` | in a PDF |
| The paper's acronyms: each underlined on the pages, and a list to find one by its letters or words | `a` | in a PDF |
| Its contents, as the PDF lists them: a list to go to a heading from (as it is typed, it narrows) | `t` | in a PDF |
| On what is under the pointer (or the mark clicked): an acronym, to where the paper spells it out (back: the back key); a question, its answer in the paper's chat; else (a highlight, a question not asked) the paper's chat with it attached | `Enter` | in a PDF |
| In a document the agent proposes to file, opened from its row on the dashboard: file it as the row says, and back to the dashboard | `e` | in a PDF |
| In a document the agent proposes to file, opened from its row on the dashboard: decline it, and back to the dashboard | `d` | in a PDF |
| Let go of the mark clicked (a click on the page away from it does too) or the words selected; then close it, back to the note (beside the note: back to the note, the paper kept as its tab) | `Esc` | in a PDF |

## A paper's marks and chat

| | Keys | Works |
|---|---|---|
| The mark above (the PDF goes to it) | `↑` · `k` | in a paper's marks (the agent's pane, beside a PDF) |
| The mark below (the PDF goes to it) | `↓` · `j` | in a paper's marks (the agent's pane, beside a PDF) |
| To the paper's chat: on the first row, about the paper as a whole; on a mark, with it attached (or the ones kept) | `Enter` | in a paper's marks (the agent's pane, beside a PDF) |
| Keep this mark, to attach several together (again: let go) | `Space` | in a paper's marks (the agent's pane, beside a PDF) |
| To the paper's chat, nothing attached | `Tab` | in a paper's marks (the agent's pane, beside a PDF) |
| To this mark in the PDF, to change its kind, comment on it or remove it (a click on the row does the same) | `→` | in a paper's marks (the agent's pane, beside a PDF) |
| Every mark | `1` | in a paper's marks (the agent's pane, beside a PDF) |
| Only the highlights | `2` | in a paper's marks (the agent's pane, beside a PDF) |
| Only the questions, the waiting ones first | `3` | in a paper's marks (the agent's pane, beside a PDF) |
| Ask every waiting question at once, answered one by one | `Ctrl+Enter` | in a paper's marks (the agent's pane, beside a PDF) |
| Let go of the marks kept; then close the pane (from the chat, Esc comes back here) | `Esc` | in a paper's marks (the agent's pane, beside a PDF) |

## Export as PDF, Word or Overleaf

| | Keys | Works |
|---|---|---|
| The next block | `↓` · `j` | in the export |
| The block before | `↑` · `k` | in the export |
| A screenful of blocks down | `PgDn` | in the export |
| A screenful of blocks up | `PgUp` | in the export |
| Put the block in, or leave it out | `Space` | in the export |
| Every block in; with every one in, all out | `a` | in the export |
| The blocks as they were found for this section | `r` | in the export |
| From a deadline: the section found before (its likelier one) | `←` | in the export |
| From a deadline: the next section found | `→` | in the export |
| The look: plain or your Omarchy theme | `l` | in the export |
| The file: a PDF to hand in, Word (its citations set, for whoever edits in Word), or a .zip for Overleaf (main.tex citing with \cite, references.bib) | `w` | in the export |
| Edit the title (Tab: on to your name; Enter: back to the blocks; Esc: as it was) | `Tab` | in the export |
| Write the PDF and open it | `Enter` | in the export |
| Open the folder it is written to | `o` | in the export |
| Close it, back to the note (or the dashboard it came from) | `Esc` | in the export |

## The margin

| | Keys | Works |
|---|---|---|
| Previous proposal (from the start of the box: into the proposals, or the other chats' lines; in a task's card, up the card) | `↑` | in the margin, in the chat's box |
| Next proposal, then the box | `↓` | in the margin |
| Do what the proposal says | `Enter` · `Space` | in the margin |
| Decline what you are talking about (a question: set it aside; a thing done: undo it) | `Del` · `Backspace` | in the margin |
| The reply was helpful (again: take it back) | `+` · `=` | in the margin |
| The reply was not helpful (again: take it back) | `-` | in the margin |
| Send what you wrote | `Enter` | in the chat's box |
| Reply to the words selected in the agent's answer (several, each attached) | `Ctrl+R` | in the chat's box, in a PDF, in a paper's marks (the agent's pane, beside a PDF), in the note, in the sidebar's lists |
| While the agent answers: stop it, your words back in the box (on a card: back to the box); in a paper's chat, to its marks; else close the pane | `Esc` | in the margin, in the chat's box |

## Settings

| | Keys | Works |
|---|---|---|
| What the agent sees of the picked calendar: its classes, or everything | `Ctrl+Shift+A` | in settings |
| Fetch the picked calendar now; on Updates, look for a new Longhand now | `Ctrl+R` | in settings |
| Open the picked folder in the file manager (the notes', the papers', the exports') | `Ctrl+Shift+F` | in settings |
| The next section of Settings | `Tab` | in settings |
| The section before | `Shift+Tab` | in settings |
| The sample note in the theme's other mode, light or dark (in its colours: that mode's colours) | `Tab` | in Settings → Appearance → Theme, in your own theme's colours (Settings → Appearance → Theme, Ctrl+E) |
| Change your own theme's colours, here; on another theme, make your own from it first | `Ctrl+E` | in Settings → Appearance → Theme |
| On a theme of your own: name it anew | `F2` | in Settings → Appearance → Theme |
| On a theme of your own: delete it, asked first (its folder goes to themes-deleted, beside your themes) | `Del` · `Backspace` | in Settings → Appearance → Theme |
| Type the colour's hex (#a1b2c3), or paste one | `#` | in your own theme's colours (Settings → Appearance → Theme, Ctrl+E) |
| Give the colour back to the page: its key taken out of the file, the page's own choice in its place | `Del` · `Backspace` | in your own theme's colours (Settings → Appearance → Theme, Ctrl+E) |
| Take back the last colour changed | `Ctrl+Z` | in your own theme's colours (Settings → Appearance → Theme, Ctrl+E) |
| Open the theme's file in your editor | `Ctrl+Shift+E` | in your own theme's colours (Settings → Appearance → Theme, Ctrl+E) |
| Find a setting, in every section | `Ctrl+F` · `/` | in settings |
| Rename the picked calendar | `Ctrl+E` · `F2` | in settings |
| Remove the picked calendar (it asks first); on a font, back to the page's own | `Del` · `Backspace` | in settings |
| Change the picked setting, or open it (a calendar: fetch it now); ←→ step one of a few choices | `Enter` · `Space` | in settings |
| Update to the newer Longhand (it quits, updates and opens again) | `Enter` | in what's new |
| The release on GitHub, in the browser | `o` | in what's new |
| Not this version: the line under the date goes until the next | `Del` · `Backspace` | in what's new |
| Look for a newer Longhand now (one request to GitHub) | `Ctrl+R` | in what's new |
| Every change, or only the highlights | `Tab` | in what's new |
| What was new in the version before | `←` | in what's new |
| What is new in the version after | `→` | in what's new |
| An update that did not finish: what it said, in its log | `l` | in what's new |
| Correct the picked note in your words (Enter too) | `Ctrl+E` · `F2` | in what the agent knows |
| Forget the picked note, or take a correction back (it asks first) | `Del` · `Backspace` | in what the agent knows |
| In the check-in: the picked line a step to the left (an empty one: the middle) | `←` | in the check-in |
| In the check-in: the picked line a step to the right (an empty one: the middle) | `→` | in the check-in |
| In the check-in: clear the picked line | `Backspace` | in the check-in |
| Keep this week's check-in | `Enter` | in the check-in |
| Skip this week's check-in (it asks first once anything is answered) | `Del` · `Shift+Backspace` | in the check-in |
| What the agent may do: the picked kind's level to the left (ask me · do it and tell me · never) | `←` | in what the agent may do |
| What the agent may do: the picked kind's level to the right | `→` | in what the agent may do |
| What the agent may do: the picked kind's next level, round | `Space` · `Enter` | in what the agent may do |
| What the agent may do: every kind back to ask me (press it twice) | `r` | in what the agent may do |
| The folders the agent may search: switch the picked one; on how far back it reads, whether a day before it may still be attached to a message | `Space` · `Enter` | in the folders the agent may search |
| How far back the agent reads: a month earlier | `←` | in the folders the agent may search |
| How far back the agent reads: a month later | `→` | in the folders the agent may search |
| How far back the agent reads: a year earlier | `Shift+←` | in the folders the agent may search |
| How far back the agent reads: a year later | `Shift+→` | in the folders the agent may search |
| How far back the agent reads: back to the default, the first day it kept | `Del` · `Backspace` | in the folders the agent may search |
| In settings and its sheets: a few rows up or down | `PgUp` · `PgDn` | |
| In the check-in: the picked line's answer, 1 to 7, then on to the next line | `1` · `7` | |

## The first run

| | Keys | Works |
|---|---|---|
| In the folder's path: complete the folder's name (several: they are listed) | `Tab` | in the first run's questions, and the model's from Settings |
| In the folder's path: choose it in the file chooser (not on Omarchy) | `Ctrl+B` | in the first run's questions, and the model's from Settings |
| Your notes folder not there (moved, renamed): choose where it is now | `Enter` | while the page says your notes folder is not there |

## Typing (the text field's own, not changeable)

| | Keys | Works |
|---|---|---|
| New line; on an empty list item, step out a level, then leave the list | `Enter` | |
| New line in the same block | `Shift+Enter` | |
| New line in what you write | `Shift+Enter` | |
| At the box's start: let go of the last chip (with words after the cursor, the first press marks it) | `Backspace` | |
| Nest or un-nest the line (or every line selected) | `Tab` · `Shift+Tab` | |
| Move; by word with Ctrl | `←` · `→` · `↑` · `↓` · `Ctrl+←` · `Ctrl+→` | |
| A screen up or down; with Shift, selecting | `PgUp` · `PgDn` | |
| Select, across lines too; by word with Ctrl | `Shift+←` · `Shift+→` · `Shift+↑` · `Shift+↓` | |
| Select the line; again: its item, list, block, section, a step wider each time, up to the note | `Ctrl+A` | |
| Select all | `Ctrl+A` | |
| Let go of a selection (Esc again: close the overlay) | `Esc` | |
| Copy, cut, paste | `Ctrl+C` · `Ctrl+X` · `Ctrl+V` | |
| Delete a letter; a word with Ctrl | `Backspace` · `Del` · `Ctrl+Backspace` | |
| In a box that asks "when?": confirm, or leave it | `Enter` · `Esc` | |
| In a table being written: the next cell, the one before, the same cell a row down (on the last row, a new one) | `Tab` · `Shift+Tab` · `Enter` | |

## Outside the page (Hyprland)

| | Keys | Works |
|---|---|---|
| Page (today's note) | `Alt+Super+=` | everywhere (Hyprland) |
| Page alongside | `Alt+Super+\` | everywhere (Hyprland) |
| Deadlines popup | `Alt+Super+U` | everywhere (Hyprland) |
| Pomo popup | `Alt+Super+O` | everywhere (Hyprland) |
| Pomo toggle | `Alt+Super+P` | everywhere (Hyprland) |
| Pomo skip | `Alt+Super+N` | everywhere (Hyprland) |
