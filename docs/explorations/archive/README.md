# Archived projects — 2026-12-06

Old work (a first master thesis brought in from Zotero, a finished course)
sat among current work: in the sidebar's list and its Alt+digit, in `#`
and `@`, on the dashboard and in what the agent reads every day. The only
way to put a project away was deleting its file, which left its `#tag` in
old notes naming nothing.

Sketched (design canvas, kept with the person): **A**, folded under the
list; **B**, out of sight and found only by name, restored in Settings;
**C**, a full-width Archive page by year; and an add-on, quiet projects
that offer themselves. **Chosen: A, with the quiet hint**, and a question
before archiving and `Ctrl+Z` after it, so archiving is a decision made on
purpose and one that is easy to come back from; every step has a mouse way
as well as a key.

What archiving is:

- **One line in the project's file**, `- Archived: YYYY-MM-DD`, beside
  `Tag:` and `Docs:` (agent/projects.py). The person's line: the agent's
  rewrites of the file can neither add nor take it out (`keep_identity`).
  Nothing moves, so links, the docs folder and sync keep working. Only a
  line that says nothing else counts ("- Archived: the old chapter" is a
  note).
- **Out of:** the list and Alt+digit, `#` and `@`, the paper's-project
  picker, inbox filing (`course_codes(archived=False)`), the agent's day
  (`knowledge_parts` names it, and carries its file only when the block
  asked about is under its tag). The dashboard drops its undated boxes and
  keeps its deadlines and dated boxes (`Next.leaveArchived`).
- **Still in:** every list of names (`allProjects`), its notes, page, week
  and Shelf, letters typed in the sidebar (under the fold), the switcher,
  search, and `project_tags` (the agent never proposes making it again).

The keys: `Del` on a project asks on its row (what leaves the dashboard,
what stays), `Enter` archives, `Esc` or any other key keeps it; `Del` on an
archived one, or inside one, brings it back at once; `Ctrl+Z` takes either
back. The mouse: an archive box (ArchiveIcon.qml, drawn) on a hovered row,
"Keep Esc" / "Archive Enter" buttons on the question (PageButton, small,
caps for their keys), "Undo Ctrl Z" on the fold while the hint shows, a
restore box (the open box, an arrow out) on a hovered archived row, and
"Restore Del" in an archived project's header. Polished 2026-12-06 after
Pedro's first try: a row's action fits inside the row's highlight, and
every button names its key as the rest of the page does.

Quiet: the runner says a project is quiet when nothing was written under
its tag for 60 days, it has no session ahead and its file is as old; the
page adds no open deadline for it and not opened in the use window
(`Tags.isQuiet`). It only says so.

`archive-*.png`: the page as built (test vault, made up; `tests/page/run.py
--host qt --only archive --shots DIR`): a quiet project, the question, the
fold with undo, the fold open.
