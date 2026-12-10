# Plan — Longhand

## Architecture
- `cli/` — single-source timer + deadline core (bash, no deps)
  - state in `~/.local/state/longhand/` (`state.json`, `deadlines.tsv`, `pomo.log`)
  - commands: start, pause, resume, toggle, reset, skip, status, stats, deadline, report
- `cli/longhand-check` — one copy of a task: brings the deadline store, the ledger
  (`ledger.json`) and the note lines in line with each other; the page and the
  popup run it. Reference: `docs/tasks.md`
- `plugin/`, `plugin-deadline/` — thin Omarchy bar widgets that read the state files
- `page/` (next) — Quickshell full-screen panel: today's note, blank page, the trigger
- `agent/` (next) — the runner: allowlist context builder, payload log, tool-less
  opencode agent, transcript + state file. Reference: `docs/diary.md`

## Steps (one at a time)
- [x] Step 1 — folder + README + this plan
- [x] Step 2 — `gh repo create pedrosekine/omarchy-student --public --source .` (done, origin set; renamed `pedrosekine/longhand` on 2026-10-16, folder `~/Projects/longhand`)
- [x] Step 3 — v0.1 CLI prototype: `cli/pomo` bash script + state file — on PATH via `ln -sfn "$PWD/cli/pomo" ~/.local/bin/pomo` (absolute target: re-link after moving the repo, or the bindings and both widgets fail with "binary could not be found")
- [x] Step 4 — Hypr bindings: `SUPER+ALT+P` toggle, `SUPER+ALT+N` skip in `~/.config/hypr/bindings.lua` (SUPER+P was taken by Pseudo window)
- [x] Step 5 — v0.2 bar widget: `plugin/` QML (`longhand.pomo`: countdown label + progress popup, left=popup, right=toggle, middle=skip). Installed as real files in `~/.config/omarchy/plugins/longhand.pomo` (symlinks not allowed there — copy on change, shell auto-reloads).
- [x] Step 6 — session counter: `pomo stats [day|week|month|--json]` (calendar week Mon–Sun) + popup segmented Day/Week/Month selector with live count. Counts `focus started` lines in `pomo.log`.
- [x] Step 7 — finish cue: `pomo bell` (desktop notification + bell sound), auto-fired once by the widget on running→expired edge. Sound: `sounds/done.wav` (Mixkit "Uplifting flute notification", free license, see sounds/README.md).
- [x] Step 8 — auto-start flow: `auto` flag in state.json, `pomo autostart [on|off|toggle]`, `pomo expired` edge handler (bell + auto-advance), popup switch. Provisional name "auto-start" — naming decision tracked in issue #1.
- [x] Step 9 — popup controls: icon buttons (play/pause, skip, reset) side by side; tap-timer duration picker (15/25/45/60 min chips when idle, tap toggles picker, tap while running pauses/resumes). CLI `pomo start [focus|break] [minutes]` with per-phase default persisted (`focus_len`/`break_len`/`total` in state.json).
- [x] Step 10 — typed minutes (idle timer is a minutes field, Enter starts) + completions-only counting (`focus completed` logged at expiry; CLI stats + popup recount).
- [x] Step 11 — microwave-style entry, no caret: plain focusable Text (cursor impossible), digits shift in (--:-2 → --:25 → 25:00 → 250:00), Backspace deletes, Enter starts, Escape blurs. (Since the bar pass, 2026-11-28, the digits are minutes — 25 is 25:00 — as the popup's hint says and `pomo start` takes them; the microwave's seconds could never be kept.)
- [x] Step 12 — deadlines (manual): `pomo deadline add|list|rm|next`, stored as
      `deadlines.tsv` (`id<TAB>epoch<TAB>title`). Free-text dates via `date -d`
      ("next friday 17:00", "in 3 hours", "3d", "by friday"); a bare day snaps to
      23:59 because a deadline means the end of that day. New `longhand.deadline`
      bar widget (`plugin-deadline/`): calendar glyph + countdown to the next
      deadline, urgent-coloured inside 24h, popup lists the next 6 with `x` to
      remove. Installed alongside `longhand.pomo` in the bar's center section.
- [x] Step 13a — deadline identity: ids are handed out once and never reused
      (high-water mark in `deadlines.seq`, self-healing from the store when the
      file is missing), and `pomo deadline set <id> [--title <text>] [<when...>]`
      edits in place. Also fixed `parse_when`: GNU date reads today/tomorrow/
      yesterday as now +/- 24h, so those never hit the end-of-day snap and
      "tomorrow" landed at whatever o'clock you typed it.
- [x] Step 13b — closing deadlines out. Store grows three columns
      (`status<TAB>done_at<TAB>grade`; old three-column lines read as open).
      CLI: `pomo deadline done|reopen|grade|hide|unhide <id>`, `list --all`,
      and `pomo report --json` (timer + stats + every deadline incl. hidden,
      the one call an agent needs). Grading an open deadline marks it done;
      hiding keeps the record for the agent but drops it from list and popup;
      `rm` still deletes. Bar counts down to the next *open* deadline only
      (`✓` when everything is handed in). Popup is a keyboard grid: rows are
      deadlines, columns are the row itself (Enter = done/undo), grade (inline
      editor), hide, remove; `d` `g` `x` shortcuts; done rows strike through
      and sink to the bottom. `SUPER+ALT+D` summons it. Gotcha: the shell's
      plugin hot-reload keeps the old compiled component, so after copying
      QML into `~/.config/omarchy/plugins/` run `omarchy restart shell`.
- [ ] Step 14 — the diary. Reference plan with files, loop, page, tests and
      phases: `docs/diary.md`. Phases, each shippable alone:
      - [x] 14.1 the page — `plugin-page/` (`longhand.page`, kind `overlay`,
            keepLoaded). Themed sheet, date, today's note as plain text, save
            per keystroke (300 ms coalesce, flush on Enter/close, atomic
            writes), Esc closes, Enter continues list items and checkboxes,
            Ctrl+Up/Down jump blocks. Block splitting in `Blocks.js` with a
            Python twin `agent/blocks.py`; `tests/test_blocks.py` cross-checks
            them. Config: `~/.config/longhand/config.json` (see
            `config.example.json`). Note created from
            `<vault>/agents/longhand/templates/daily.md` by whoever gets there
            first — the same file is set as Obsidian's daily-notes template.
            Install: copy to `~/.config/omarchy/plugins/longhand.page/`, add
            `{"id":"longhand.page"}` to `plugins[]` in shell.json, bind
            `SUPER+ALT+=` → `omarchy-shell shell toggle longhand.page '{}'`.
            Gotcha: overlays are toggled via the `shell` target, not their id.
      - [x] 14.2 the loop — `agent/longhand-agent` (Python, no deps): builds
            the payload from the allowlist (note minus private blocks and the
            link line, knowledge files, curriculum folder, `pomo report`),
            logs it to `~/.local/state/longhand/payloads/`, runs
            `opencode run --pure --agent longhand --format json` with the
            tool-less agent in `agent/opencode/longhand.md` (DeepSeek 4.1
            flash via OpenCode Go), parses one fenced JSON block (reply,
            proposals, suggestions, knowledge), and applies it: transcript
            `agents/longhand/daily/<date>.md`, state `<date>.json`, knowledge
            files (path-guarded), `cost.tsv`. `guard_write` refuses any path
            under the daily folder. Page triggers: Enter after a checkbox /
            `@` / `?` line, a tick, and page open (skipped when nothing is
            new); runs launch only after the save has landed; header mark
            brightens while running, accent when a reply waits for a block
            still in the note. Tests: `tests/test_agent.py` (stub opencode:
            allowlist, no-write, apply, quiet open, private day) — all green.
            CLI: `deadlines.tsv` is 8 columns (`subject`, `link`), `pomo
            deadline add/set --subject --link`, `list --subject`, `pomo start
            --for <id>` carried into state and every log line. First real
            run: silent open pass $0.0009; a mention got a specific,
            evidence-based reply for $0.0005. Watch: model latency varied
            1 s → 10 s → 50 s across three calls; provider-side.
      - [x] 14.3 the overlay — blocks the agent has seen are veiled (a
            half-transparent wash in the sheet's own colour over the text, so
            the theme decides the look); blocks with a reply get a gutter
            mark, accent until looked at, dim after. The margin: a second,
            narrower sheet to the right showing the reply, proposals, and
            the dive-in chat for the block under the cursor (or the nearest
            one above when the cursor sits on a blank line); looking at it
            for a second marks it read (`longhand-agent ack`). `Ctrl+Enter`
            focuses the chat field, Enter sends (`longhand-agent chat`
            continues the block's opencode session), Esc returns to the
            note. Bar glyph `󰏫` (the plugin is now `overlay` + `bar-widget`)
            toggles the page and turns active when a reply is unread.
            `AgentState.qml` reads today's state file for both. Gotcha: the
            page is keepLoaded, so QML changes need `omarchy restart shell`,
            not just a copy. Revised the same afternoon: Enter/tick only
            *stage* a block (hollow mark), `Ctrl+Enter` sends; keys moved to
            `Alt+Up/Down` (blocks), `Ctrl+Up/Down` (block start/end),
            `Alt+Right` (chat), `Alt+Left`/Esc (back). Then once more: Enter
            on a signed line stages *and* asks in the margin with *no*
            preselected (arrow + Enter sends); `Ctrl+Enter` sends only a
            signed block. `languages` list in config; the runner detects the
            block's language by stopwords and states it in the payload,
            after a Dutch reply to an English note. Open-pass observations
            kept in state under `observations` for the suggestions panel.
      - [x] 14.4 proposals — the margin lists the agent's proposals under the
            reply; `Alt+Right` focuses them (then the chat field), Enter
            accepts one: `longhand-agent accept --hash --index` runs `pomo
            deadline add` with title/subject/link/when, records the new id
            in state and transcript, never twice. The prompt now flags
            disagreements between the note and the deadline store (the
            store is the truth). Tasks panel on `Ctrl+T`: `longhand-agent
            tasks` lists every open checkbox across daily notes (read-only),
            last seven days open, older folded; Enter ticks — today's note
            in the editor, another day's file rewritten one line, atomic —
            because the page is the one writer. Verified end to end: a
            checkbox line → prompt → yes → proposal → Enter → deadline #5 in
            the store (then removed). Gotcha: copying a QML file into the
            plugins dir closes the running overlay even though the code is
            not replaced; restart the shell instead. Revised after use: a
            checkbox list is one submission, staged when the list is left
            (runner takes `--hash h1,h2,…`, one record per item sharing a
            `group`); the margin is on-demand only (`Alt+Right`/`Ctrl+T`);
            the send prompt is a washed line under the cursor; `- []`
            autocorrects to `- [ ] `.
      - [x] 14.5 knowledge — the payload now carries an "Intentions and
            outcomes" section computed locally from the last 14 days of
            checkboxes (done vs open, per day), so `patterns.md` rests on
            facts; the prompt says what each knowledge file is for.
            Suggestions: deduplicated by content-word overlap against the
            day's list and against `knowledge/dismissed.md`, a file the
            runner writes and the model may only read; the payload lists
            dismissals as "do not raise again". `longhand-agent next` lists
            open tasks plus undismissed suggestions and open-pass
            observations across the last 7 days; the `Ctrl+T` panel is now
            "what's next": tasks on top, "from the agent" below, Enter ticks
            a task or waves off a suggestion. `curriculum` folder in config
            (`agents/longhand/curriculum`); `longhand-agent curriculum`
            converts PDFs to markdown once with pdftotext; `.md` files there
            are always in the payload. `- []` and a bare `[]` at line start
            become `- [ ] `.
      - [x] 14.5b alongside — the same content tree reparented into a
            Quickshell `FloatingWindow` (title "Page — today's note"), which
            Hyprland tiles like any app. `SUPER+ALT+backslash` summons it
            (`{"shape":"alongside"}` payload), `Ctrl+P` or the header "pin"
            mark flips between overlay and window, Esc does nothing in the
            window, closing the window closes the page. The margin opens
            inside the window (45% width) instead of beside the sheet.
      - [x] 14.6 rendering — `NoteEditor.qml`: one text field per *line*,
            not per block, with the markdown that only says what kind of
            line it is (`# `, `- [ ] `, `1. `, `> [!private] `, indentation)
            lifted off and drawn instead ("always drawn", chosen over raw
            markdown under the cursor). `Rows.js` derives the rows from the
            text and keeps prefix + body == line, so the note changes only
            where typed. Blank lines are drawn as one empty line each, and
            the arrows stop on them (2026-12-05; they were block space,
            skipped by the arrows).
            Enter carries list and quote markers, Backspace at a line's
            start drops its kind, then its indent, then joins; Ctrl+L ticks;
            (2026-10-19: Enter on an empty nested item steps out one level,
            as Shift+Tab and Notion do, and leaves the list only at the
            outermost; Backspace takes the indent a level at a time);
            undo is the editor's own (cross-field). Page logic (staging,
            send prompt, panel) is unchanged and talks to the editor through
            the same `text`/`cursorPosition`/`insert`/`remove`. Not yet:
            selecting across lines (selection is per line).
            `tests/tst_editor.qml` drives it offscreen with qmltestrunner.
            Inline emphasis is drawn too (`Emph.js`, 2026-10-15): a row with
            `**bold**`, `*italic*`, `` `code` `` or `~~struck~~` in it becomes
            rich text whose plain text is still the body character for
            character, markers in a one-pixel transparent span, so every
            offset above holds; a row without emphasis stays plain text.
            `tests/tst_emph.qml` proves the drawn text strips back to the
            body.
      - [x] 14.6b overlay and window side by side — the shell's `toggle`
            hides a plugin whose `opened` is true, so SUPER+ALT+= closed the
            window. `opened` now means the overlay only: with the window
            open (anywhere), SUPER+ALT+= brings the overlay up, the one sheet
            moves into it and the window shows "on the overlay"; Esc or the
            key again returns it. SUPER+ALT+\ while the overlay is up moves
            the sheet to the window. Only opening from nothing runs the
            automatic pass.
      - [x] 14.6c size — body type is the shell's `title` token (14 px at
            the default base-size, was `heading`, 16), so the page sits with
            the terminal and GTK apps. Browser-style zoom of the whole page
            (type, spacing, margins, panel; not the window's own size):
            Ctrl+= / Ctrl+- / Ctrl+0 over 67–200%, shown in the header for a
            moment, kept in `~/.local/state/longhand/page.json`.
      - [x] 14.6d find — Ctrl+F opens a line under the date; matches are
            case-insensitive, in the rows' words only (never the lifted
            markdown), painted under the text (current one stronger) and
            counted "n / m". Enter / Shift+Enter step with wrap-around;
            Ctrl+Enter selects the match and closes; Esc returns the cursor
            to where the search began.
      - [x] 14.6e sidebar — Ctrl+B (Ctrl+Shift+B since 2026-10-15, when
            Ctrl+B became bold), hidden unless asked (diary.md decisions
            log, 2026-10-09). Lists the daily folder (FolderListModel,
            watched) by date, newest first, by month; names in the
            configured format and the common older ones (`Days.js`).
            Enter/click opens a day in the same sheet, editable; the save
            for the old day lands first. `Service.openDate`, `AgentState.date`,
            and `--date` on run/chat/ack/accept carry the agent to that day;
            notes named in another format get "agent off". Only today is
            ever created from the template.
      - [x] 14.6f calendar — the sidebar list became a month grid: a day's
            number full where a note exists, faded where none does; today
            dotted, the open day outlined. Arrows move by day/week across
            month edges, Ctrl+Left/Right and PageUp/Down by month (day
            clamped), Home to today. A day without a note opens empty with
            the template's header held ready, and its file is written only
            once something is typed (`Service.exists`). `weekStart` in the
            config, else the locale.
      - [x] 14.6g selecting across lines — a selection that crosses a line
            (Shift+arrows past the edge, a mouse drag, Ctrl+A) is held by
            the editor as text offsets and painted under the words; typing,
            Backspace/Delete, cut/copy/paste (markdown included), Enter and
            Tab/Shift+Tab act on all of it. One pointer area over the lines
            does placing, dragging and double-click words; presses on a
            checkbox pass through. `tests/test_agent.py` now dates its
            fixtures from today (recency is judged against the clock).
            2026-10-19, tested by simulated mouse: a triple-click takes the
            line, a drag held after a double or triple click grows by words
            or lines, Shift+click carries on from a double-clicked word, a
            wrapped line is painted on every visual line, and a blank line
            no longer opens under a drag (it moved the lines below).
      - [x] 14.6h deadlines and notes, one thing (decided 2026-10-10, see
            diary.md). Subjects became projects (`--project`, `--subject`
            kept as an alias; `knowledge/projects/`). A checkbox line can
            stand for a deadline: `- [ ] words #tag 📅 2026-10-16 17:00 ^d6`
            (Obsidian Tasks date + block id; the store's link is
            `[[stem#^d6]]`). Ways in: a cue at the end ("due/by/until/
            before/📅 <date>") recognised as typed and bound on leaving
            the line (since 2026-10-13, see below); Ctrl+D (bind, reschedule,
            clear to unbind); accepting an agent proposal (it binds the line
            it names, anywhere in the submission — no such line, no
            binding); Enter twice on an
            unwritten deadline in what's next. The store wins: page edits go
            to it at once (tick → done, words → title, #tag → project), store
            edits reach the line when its note opens, a removed deadline
            leaves the date as text; deleting a bound line asks (a cut does
            not). Calendar corner marks (accent open, urgent late, hollow
            done) and the day's deadlines under the grid (Tab, Enter goes to
            the line); what's next leads with deadlines; the popup's `o`
            opens the line, done ones leave the list the day after and
            ungraded ones wait in a folded row. Tests: tst_bound.qml,
            test_pomo.py, and an IPC-driven run of every path on a scratch
            store.
      - [x] 14.6j stabilise (2026-10-11, after an assessment) — an unreadable
            store no longer strips anchors; prompts take arrows+Enter, never
            a letter; deleting a bound line hides the deadline; ticks from
            what's next find their line by its words (Tasks.js); line
            tracking resets per note and a rename lands on close; the open
            note is watched for outside edits (Obsidian); `pomo` locks the
            store (eight racing adds gave duplicate ids before); the runner
            queue is FIFO; "today" follows the clock. tests/page/run.py drives
            the page live over IPC (21 checks). `longhand-agent stats` and the
            page's local usage log, for the freeze.
- [x] 14.6k theme (2026-10-11, the last change before the freeze) — the page
      draws in the Omarchy theme's palette by role (ThemeColors.qml, read from
      the theme's colors.toml and re-read on a theme switch): headings h1–h4
      four kinds of thing (2026-10-15, spaced out 2026-10-16 — H1 the theme's
      one chroma, lifted to 4.5:1 if fainter and deepened up to 1.3× if it
      sits within ΔE 45 of the text; H2 that colour halfway to the prose; H3
      the prose; H4–H6 `dim`. Adjacent levels are at least ΔE 15 apart, which
      contrast alone does not give you. A palette with no chroma to lend
      walks the prose down to its grey in thirds instead), search
      matches yellow and the current one orange, the theme's own selection, a
      ticked box green, bullets and numbers in the accent, a private callout in
      magenta. Secondary text uses the theme's grey only if it reads at 4.5:1
      (faint things at 3:1); otherwise the foreground faded no further — most
      stock themes' `muted` is a 1.5–3:1 comment grey.
- [x] 14.6l projects in the sidebar (2026-10-11, the one agreed exception to
      the freeze: it keeps tomorrow's tag convention from sprawling).
      `longhand-agent projects` reads knowledge/projects/*.md — tag from a
      `Tag: #x` line (else the file name), name from the H1, next session
      from `- Mon 12 Oct: 10:45–… (Room)` lines — and the calendar lists them
      soonest first. Enter starts a class (`# Course #tag` at the end of
      today's note, cursor under it); Ctrl+Enter puts the tag at the cursor.
      The five courses' files were written from the IT:U timetable feed.
      - [x] 14.6i projects for notes (2026-10-15, the first thing off the
            parking lot once the freeze lifted). `longhand-agent sections
            --tag <tag>` gathers every section of a project's tag across the
            daily notes, newest day first: a tagged heading claims
            everything under it until the next heading of the same or a
            higher level, so an H2 never ends an H1, and a tagged heading
            inside a section of the same tag is part of it rather than a
            second copy. Each section carries its title (the heading
            without the tag), the headings under it as its index, its
            checkbox counts and a preview. In the sidebar's projects, `→`
            (or Shift+click) opens the project in the margin; Enter opens a
            section in the sheet with the cursor on its heading, found by
            its words rather than its line number, in whatever day it was
            written. Found on the way: a page opened from nothing kept the
            panel the last session left open, squeezing the sheet — the
            margin is on-demand only, so a fresh open now shows the note
            alone. Tests: `tests/test_agent.py` (the claiming rule),
            `tests/page/run.py` (the list, the jump, the fresh open).
- [x] **Freeze, 2026-10-11 → 2026-10-25: fixes only, use it.** At the end,
      `longhand-agent stats --since 2026-10-11` and decide with it:
      - habit — days written in, days the page was opened, minutes;
      - intention → outcome — checkboxes ticked / written (0/17 before);
      - deadlines — bound from a note vs elsewhere, closed by their time;
      - finding — calendar and past days opened, find used (the case for
        projects); #tags used unprompted;
      - languages — blocks per language (the case for multi-language cues);
      - focus — pomodoro sessions (0 since 2026-09-17).
- [x] **Freeze lifted 2026-10-15**, ten days early: a week of classes had
      given it enough to say. `longhand-agent stats --since 2026-10-11`:
      - habit — 4 of 5 days written in, 4 with the page opened (20 opens,
        371 min), 1324 words. **The habit took; that was the question.**
      - intention → outcome — 2 of 22 checkboxes closed (0/17 before).
        Still the weakest number in the tool.
      - deadlines — 29 added, 18 bound from a note line, 2 closed. None
        closed "by their time" because nothing is due before 2026-10-30:
        **that axis cannot be judged until November.**
      - finding — calendar 31, past days 11, three tags used unprompted
        (#intsem #respro #hfpi). **The case for projects, confirmed.**
      - languages — 61 English blocks against 3 Portuguese. **Multi-language
        is refuted for now**; it stays on the lot, further down.
      - focus — 0 pomodoro sessions in a month. **Focus mode is refuted**
        on the same terms; the pomodoro is vestigial, not yet removed.
      - the agent — 15 runs all week, $0.0303, and the send prompt answered
        **yes once against no 41 times**. 10 of those were the 10-13 prompt
        storm; the other **31 were separate, deliberate declines**. A week
        of real writing showed the agent nine blocks. The premise — writing
        alone with a partner — is the one thing use did not pick up. What
        the student says about it is the three notes below.
- [x] After the freeze: take from the parking lot below, with the stats in
      hand. Chosen 2026-10-15: projects for notes (1), the one item the
      numbers confirm.

## Parking lot

What is waiting, and only that, in the order it is worth doing; each says
what it needs. New ideas land here first (date, where they came from, what
they need) rather than in code. Cleaned up on 2026-10-17: what is done or
decided against moved out of the way — to the record at the end of this
section, word for word, and to the diary's decisions log. Again on
2026-12-09: the items built since went to the head of the record, word for
word, keeping their numbers (code and notes cite them by number), so the
gaps here are theirs.

### Open, in order

*Items 0 and 1: built, in the record below.*

2. **The agent's cheap tiers** (2026-10-14, "the agent's tools" in the
   record). *Self-knowledge*: "how do I add a deadline?" answered from a
   payload section listing what the CLIs and the page can do — static,
   auditable. **Built 2026-10-18:** `agent/manual.md`, written by hand, its
   keys named by action (`{key:deadline}`) and filled in by `manual.py`
   with the student's own keys (Shortcuts.js with keys.json, and
   Hyprland's as they are), so a moved key reads right. A block that asks
   how to do something carries it whole; every other block run names it,
   and the agent can ask to read or search it like a course document. The
   margin prompt answers from it only, the keys exactly as listed, and says
   so when Longhand does not do something. First real answer: "How do I
   move a task to another day?" → the dashboard, `t`, a day in words — a
   do-date, not the deadline. *Observability*: `longhand-agent explain --date D`, answering
   what it saw, said, cost, and why it was silent, from logs, never notes.
   The third tier (internet, tools for the student's agent) cuts against
   principle 3 and stays a decision, not a build.
3. **How far does private go?** — *for blocks, decided 2026-10-27*: a box in
   a private block never becomes a deadline. Still open for a whole private
   day: a dated box there still binds. With Ctrl+P
   making a block private in one key (2026-10-27), this matters more. A dated checkbox
   in a private note still binds, so its title, project and date are in the
   store, and every payload carries the store whole; calendars shared whole
   make the boundary matter more. Three ways out, in the record; plus a key
   (built 2026-10-27: Ctrl+P makes a block private, Ctrl+Shift+P the note)
   and a visible treatment for the block-level `[!private]` callout (the
   treatment is built: B · Paper, item 9's step 6, for notes and blocks alike).
4. **Structure** — split `Page.qml` (5,822 lines on 2026-10-17, 6,337 by
   the 18th). *First pass done 2026-10-18*: the five sheets beside the note
   — the dashboard, settings, keys, the sidebar, the margin — each in a file
   of its own (`Dashboard.qml`, `SettingsSheet.qml`, `KeysSheet.qml`,
   `Sidebar.qml`, `Margin.qml`), moved by `tools/extract_sheet.py` with
   their bodies unchanged; `Page.qml` is 4,415 lines. Left: the note sheet
   itself (most coupled to the editor), and the logic — bound lines, the
   runner queue — into `.js` libraries with unit tests. Install by symlink
   is out: the Omarchy plugin folder refuses symlinks, so the install stays
   a copy. One deadline-store parser for both plugins, still to do. Before
   item 5. *Second pass 2026-10-30*: what a dashboard row says (dates,
   ages, the silence clock, a course's name, where a box came from, the
   agent's rows) is `Say.js`, with its first unit tests
   (`tests/tst_say.qml`); `Page.qml` was about 7,600 lines. *Third pass,
   the same day*: the runner queue is `Queue.js` (`tests/tst_queue.qml`),
   and what the page did with bound lines joined `Bound.js`
   (`tests/tst_bound.qml`); `Page.qml` is 7,335. *Fourth pass, the same
   day*: what's next, the dashboard's order, is `Next.js`
   (`tests/tst_next.qml`, which found and fixed two faults: a document
   never reached its course's band, and the closed deadlines' order was
   the sort's to pick); `Page.qml` is 7,128. Left: the note sheet's view,
   kept on purpose — the page's logic reaches its editor 159 times, and
   moving it buys length, not tests. *One deadline-store reader for both
   plugins, the same day*: `plugin-page/Store.js` (`tests/tst_store.qml`),
   copied beside the popup by `tools/install-plugins`, which replaces the
   README's `cp -r` lines.
   *Fourth pass, 2026-11-16*: what the paper reader had put in `Page.qml`
   — the paper's room (its marks as a list, what is attached, the strip,
   the keys) in `Paper.qml`, what was read on a day in `ReadToday.qml` —
   tested alone against a stand-in page (`tests/tst_paper.qml`); the one
   process reading the days stays in `Page.qml`, so both load in the test
   runner. The move found one thing broken by it: READ no longer followed
   new marks (a name left behind), fixed in the move. `Page.qml` is 8,397
   lines (8,546 before). Only the reader's part: another session was
   changing the rest of `Page.qml` that day.
5. **A project as one continuous page** (2026-10-17, the consistency
   grilling). Every section of a project in one scroll, newest first,
   editable in place, each edit landing in its day's note. Needs writing
   another day's note while it is on screen and finding blocks by identity.
   *A first part, 2026-11-16*: the project's view in the sidebar lists its
   **papers** — every reading note carrying its tag (`longhand-read
   papers`), the newest marked first, with their highlights, questions and
   those still waiting — between its documents and its sections, the three
   walked as one list; Enter opens a paper where it was left. Its documents
   that are PDFs in the vault open in the page's reader now, not in another
   application. *Replaced the same day by the one-list view (below).* *A second part, 2026-11-16, for the master thesis*: the
   **project's page**, read-only — P on a project (or inside one), or
   its "Project page" row (since 2026-11-21; before, "→ the project's
   page" under its name). The runner (`longhand-agent
   project-page --tag T`) gathers into one note: the next session, the
   project's open deadlines (overdue said), the "## Now" of its folder's
   README, its papers (questions waiting, with their words; being read; not
   marked yet — the folder's PDFs under a literature-named folder count as
   papers before any mark), its working files (the folder's top-level notes
   and its own PDFs, never `archive/`, `build/` or dot folders), and every
   section of its tag in the daily notes, newest first, linked to where it is
   written, boxes shown as ☐/☑/☒ with their due day (never as boxes, so
   nothing counts them twice). The folder: a `Folder:` line in the project's
   knowledge file, else `projects/<tag>` or `projects/<tag>_…`, the one
   worked on last (`thesis_itu`, not `thesis_fhooe`). Private days and
   blocks are left out, the days counted. It is written to
   `~/.local/state/longhand/pages/<tag>.md`, never into the vault, so
   nothing private-adjacent travels with the vault; opened again, it is
   written again. Read-only means it is not asked about and not exported
   (it is gathered from notes that are). Still to come: editing in place,
   each edit landing in its day's note.

*Items 6, 7 and 8: built, in the record below.*

9. **Notes beyond the calendar** (grilled 2026-10-26; the design is in
   `docs/files.md`). Built in this order, each step shippable alone:
   1. ~~**The horizon.**~~ *built 2026-10-26* (`docs/files.md`, "The
      horizon"). The agent sees daily notes only from 2026-09-17
      onwards, set in Settings → what the agent may search. This closes a
      real exposure: every daily since 2021 was in the agent's search.
   2. ~~**Spaces.**~~ *built 2026-10-27* (`docs/files.md`, "How it is
      built").
      - Time and Files in the sidebar, switched by `Ctrl+Shift+[`/`]`, a
        swipe, Ctrl+scroll or the marks at its foot.
      - Each space has its own tint, and the essentials stay at the foot.
      - The Files tree shows `human/` (editable) and `agents/` (read-only).
      - The runner's write guard widens to the whole notes root.
   3. ~~**Ask about this note**~~ *built 2026-10-27* (`docs/files.md`,
      "Talking about a note"). In the header, Ctrl+Shift+Enter on a file's
      block, and the context blip when the keys move to the agent's pane.
   4. **The read view, researched and prototyped:** images (source shown on
      the cursor's line), wikilinks with a back history, tables, then
      Mermaid through Pele. *Images, links and tables built 2026-10-27*
      (`docs/files.md`, "How it is built … images, links, tables"); Mermaid
      parked (see *Not built, on purpose*).
   5. ~~**PDFs**~~ *built 2026-10-27* through `QtQuick.Pdf` (`docs/files.md`,
      "PDFs").
   6. ~~**How private looks.**~~ *built 2026-10-27*: five mockups compared,
      **B · Paper** chosen and built (`docs/files.md`).
   *A third part, 2026-11-16, the design study "readings and notes"*: the
   project's view is **one list** (`ProjectView.js`, `tests/tst_projectview.qml`)
   instead of documents, papers and sections stacked, where thirteen unread
   papers pushed the person's own writing off the sidebar. **Open** first —
   unticked boxes, then questions waiting in its papers (more than six: five
   and a fold) — then **by day**, sections and reading days together, newest
   first (a heading-less day of only open boxes is in Open already, not
   twice; a paper's title under its newest day only), then the **Shelf**
   (papers not begun) and **Files** (the folder's own PDFs and filed
   documents), each folded to a line. Papers are cited from the folder's
   `.bib` by key (`longhand-read papers` gives `cite` and per-day `days`).
   Enter by kind; a question opens its paper on that mark (`PdfPane.showAfter`).
   The selection is a row's key, so it holds when the list is read again.
   Four directions were weighed (two lenses, one stream, a hub, open loops
   first); this is the stream with open loops on top. Screenshots:
   `tests/page/shots.py OUT --scene project`.
   *This week and its pages, 2026-11-21* (from a look at the real #thesis
   view: thirteen day rows took two thirds of the sidebar, while the two
   pages that gather them were two grey caption lines). By day is now
   **this week**, Monday to Sunday as the week's page counts it, headed by
   the **Week page** as a box of its own: what it is for (a supervisor
   update, the diary) and what is in it now ("1 paper read · 2 questions to
   bring"). The days before fold into one line that names their meetings
   ("Earlier · 5 days · Bernd Meeting, Kick-off"). The **Project
   page** is the same kind of box under the name. Both are rows the arrow
   keys reach (a project still opens on its first open row, its page one
   key up), Enter opens them, P and W still do. A paper read is marked ❝
   (someone else's words) and a section ✎ (the person's own writing); a
   reading row no longer repeats "read" or its paper's title. Mockups
   weighed (three placements of the pages, four ways to tell a paper from
   a note; chosen: the pages where their subject is, with glyphs) were
   drawn from the student's own notes and are kept out of the repo;
   `docs/explorations/project-pane/` says what they showed.
   What would tell: is W opened more now that it says what it is for, and
   is Earlier opened at all.

   Waiting inside it:
   - the mixed folders (`projects/`, `reference/`, `inbox/`): whose are they,
     and how do they show?
   - ~~tabs~~ *built 2026-12-06* (a paper, a note or a day beside the note
     in a tab; `Ctrl+Tab` between them since 2026-12-07);
   - ~~a fuzzy switcher, if the tree's filter is not enough (its key is
     decided: `Ctrl+O`, `docs/keys-proposal.md`)~~ *built*: projects
     2026-11-17 (item 19), notes, papers and views, and `?` across every
     note, 2026-11-20 (item 25);
   - **a new note** (2026-10-27, the keys grilling): creating a note file
     in Files, on `Ctrl+N` as in Obsidian, Notion and Craft. Not built;
     `Ctrl+N` is kept free for it.

   ~~**Formatting inside quotes and callouts**~~ *built 2026-10-27*: the
   layered reading in the editor, boxes inside callouts in both task
   readers, private boxes on the dashboard with a lock, never to the agent,
   never a deadline (`docs/tasks.md`, "Boxes inside quotes and callouts"). (found 2026-10-27, the
   student's ask: bullets and checkboxes in a private block). A line is read
   for one kind only, and `>` is checked first, so whatever follows it stays
   raw text: `- `, `- [ ]`, `1. `, `## `, a nested `> `, a fence, a table or
   a picture. The same holds for a `>` line indented under a list item.
   Inline formatting (bold, italic, code, links) does work there. The task
   readers (`Task.js`, `task.py`: `^(\s*)[-*+] \[`) see no box inside any
   callout, so such boxes are missing from the dashboard, the check and the
   lifespans. Also: bold that holds a link breaks, because links split the
   line before emphasis is read.
   - **The fix (proposed):** read a line's prefix as layers, the indent and
     then any number of `> `, and read the rest as a line of its own. The
     row draws the quote or private paper for the layers, then the inner
     kind as usual. Enter, Tab and Backspace work layer by layer.
   - **Then** the task readers learn the `> ` layers.
   - **Decisions before that:** do private boxes show on your dashboard
     (with a lock, and no way to talk about them with the agent)? Does a
     dated box in a private block become a deadline (item 3)?

   Left by the build (2026-10-27), roughly in the order worth doing:
   - ~~**Asking about a PDF.**~~ *done by item 15* (2026-11-15): the
     paper's chat.
   - **The read view's keys** (from the research):
     - `Space` on a picture's line for a lightbox, and arrows between the
       pictures;
     - Tab between links, with `Space` to preview one.
   - ~~**A table too wide**~~ *built 2026-11-14*: it scrolls sideways in
     its block (`docs/files.md`, "Tables"; `tst_editor.qml`).
   - **`@` in the agent's box** points at other files, not only at blocks of
     the open note.
   - ~~**Helpful / not helpful** on a note's answers~~ *built
     2026-11-14*: as the day's, with the weekly review and eval cases
     (`docs/files.md`, "Talking about a note"; `test_note.py`).
   - **The blip on a dashboard row.**
   - **PDFs:** ~~remember the place between openings~~ *built 2026-11-14*
     (`PdfPlaces.js`, `tst_pdfplaces.qml`); ~~a dark reading mode~~ *built
     with item 15, 2026-11-15* (`i`, inverted pages).
   - **Embedded notes and blocks** (`![[Note#^id]]`) drawn inline; footnote
     previews.

*Items 10 and 11: built, in the record below.*

12. **An agent's line says where it came from** (grilled 2026-11-03; the
    design is `docs/agent.md`, "Where it came from"): an accepted #thesis
    deadline was written at the end of the day's note, inside the #dtm
    section, which then counted it; #thesis found nothing; and nothing said
    why it was there. Faults first, no decision needed — *built
    2026-11-03*: a deadline's line goes where a step's does, and the
    fallback is the top of the note, never the end (`Bound.placeAt`, which
    `insertAt` and `doPendingWrite` now share; `tests/tst_bound.qml`); the
    place line says "Master Thesis · in Speculative Environments › Watch and
    read list" rather than naming the thesis over #dtm's headings, and a
    band never takes its name from such a box (`Say.inOwnCourse`;
    `tst_say.qml`, `tst_next.qml`); a section no longer counts another
    course's box, and the sidebar's sections also find a box by its own
    `#tag` (`tagged_sections(boxes=True)` — the model's project context is
    unchanged; `tests/test_agent.py`). One test leaned on the fault: a
    declined do-date was offered again only because writing its line at the
    end moved it into #intsem and changed its key. Left: the design: the
    ledger records the chat a proposal was accepted from; every
    agent line's origin shown in a dim line under it with the cursor or the
    hand, and on the dashboard row; kept through rewording and, for a
    deadline, through Obsidian edits by its `^dN`; a task born in another
    chat starts its own conversation from it (first line, Enter, read as
    background); the chat's name a link to the agent's pane.
13. **A note's blocks as a PDF to hand in** (2026-11-04, the student's
    need: Reflective Research Diary 1 for #studio, due 6 Nov, from the
    2 Nov note but not all of it — Longhand's agent link, the "one diary a
    week" checkbox and the `#studio` tag would make it not delivery-ready;
    Obsidian's own export takes the note whole). Decided that day: the
    section under the cursor, from its upmost heading (the title) to the
    next heading as high; blocks ticked in or out, the agent link,
    checkboxes and private blocks out to start; the layer's marks gone
    (tags, task dates, block ids, wikilink brackets), the words never
    changed; name, project and day in the header; `~/Downloads` by
    default, which the Downloads inbox must then never take for a course
    document; two looks, minimal (white, black headings) by default and
    omarchy (the theme's colours as it is made); `Ctrl+Shift+E`; pandoc
    and xelatex on demand, nothing resident. In slices:
    **(1)** the command — *built 2026-11-04*: `longhand-agent export`
    (`agent/export.py`; `--line`, `--select A:B`, `--blocks`, `--title`,
    `--look`, `--list` for the sheet), Settings' `export` (author, dir,
    look, font) read from config.json until the sheet writes it, the PDF
    moved into place whole, an earlier export of the same title replaced
    but never a file it did not make, `exports.json` the record that the
    inbox's filing skips (`documents.proposals(skip=…)`);
    `tests/test_export.py`. Diary 1 made with it the same day.
    **(2)** the sheet — *built 2026-11-04*: `Ctrl+Shift+E` in the note
    (`plugin-page/ExportSheet.qml`), in the note's place as a PDF is
    rather than beside it — the right pane is the agent's, and export has
    no agent in it. The section's blocks, each ● in or ○ out with why;
    ↑↓ (j/k), Space in or out, L the look, Tab the title, Enter writes,
    Esc back. A selection, across lines or inside one, ticks only the
    blocks it touches. The words counted as blocks go in and out (each
    block's own count in `--list`). The note is saved before the runner
    reads it; the PDF opens in the PDF pane, which now takes a path
    outside the vault. Live checks 12y in `tests/page/run.py`. **(3)** from a
    deadline's row on the dashboard — *built 2026-11-04*: `Ctrl+Shift+E`
    on a deadline, or a box with a date. A deadline's line is rarely in
    the section that does its work (Diary 2's box sits at the top of the
    3 Nov note), so the section is found: its course's headed sections
    written by its day, those whose heading shares the most words with
    its name first, then the newest (`export.candidates`; `export --for
    NAME --tag T --due D --pick N`). The sheet says which day it took and
    of how many, ← → for another, and warns when that day was made into a
    PDF before — Diary 2 found Diary 1's section the day it was built, as
    Diary 2 was not written yet. Named after the deadline; never closing
    it, which stays the person's step; Esc back to the dashboard. Live
    checks in 12y.
    **The export pass** (2026-11-28): sections written after the deadline
    are reachable too, last and marked late, and a heading sharing no word
    with its name is put after, never dropped; the "made into a PDF
    before" warning is per section, not per day. Fenced code is one block,
    written as it is; inline code keeps its `#` and brackets; arrows go as
    the note draws them; a callout without a title says its kind; the
    omarchy look draws code and ==highlights== readably on a dark ground;
    the face is the page's own Adwaita Sans, from its cuts. Rows show the
    words that go and say what a picture or embedded note will miss;
    picks are by line and words, so two alike are two; a selection into
    the next section takes its blocks. Listing and writing are two
    states and nothing changes what is being written; the footer names
    the file and says when it replaces one; the name is typed in the
    byline; a section's last picks come back this session; going to the
    note lets the sheet go, and a deadline's PDF goes back to the
    dashboard.
    **The review** (2026-12-09): `A` every block in (all in: all out),
    `R` the blocks as found, `O` (or a click on where it goes) the
    folder; "Export" wherever it is named, its look "plain" as in
    Settings; the top line wraps on a narrow sheet.
    Waiting inside it: remembering per project what was left out (the
    diary repeats ten times), once the sheet is in use.
14. **A `/` menu in the note** (2026-11-04, asked with item 13): `/` at a
    line's start or after a space lists what can be done to the block or
    the selection, narrowing as you type — export first, then the
    block's other actions (private, chat, a deadline). It would reuse the
    `@` list. Not built: `Ctrl+Shift+E` with a selection already exports
    a block or what is selected, and the menu is bigger than export.
15. **Reading papers in Longhand — next to build, designed** (2026-11-14, the
    student's ask: "Longhand as a PDF visualiser where the agent helps with
    reading, highlighting and understanding a paper well"). Today a PDF
    opens read-only in the note's place (scroll, find, size, `o`), and it
    now opens where it was left. **Decided 2026-11-15** (a grilling, then
    mockups of three layouts and four variants of the chosen one):
    - **Which PDFs:** any PDF opened in the page. Its project is guessed
      when obvious (opened from a task line: that line's project; inside a
      project's folder: that project), else offered once on the first
      highlight with the `@` list; Esc leaves none. A reading may carry
      several tags, and the project's page gathers its readings.
    - **Where highlights live:** a reading note per paper in one folder
      (`human/Readings/` by default, set in the config), created on the
      first highlight, never on opening. Its link to the PDF at the top is
      what ties them, not the name: names that collide get the PDF's folder
      added ("lecture1 (Mechatronics)"); a PDF moved outside Obsidian is
      found again by file name and relinking is offered. The PDF itself is
      never written to.
    - **A highlight in the note:** a quote block, page order, with its page
      link and day — `> the words` / `> — [[paper.pdf#page=12|p. 12]] ·
      2026-11-15` — and the person's own note under it if any. Redrawn by
      finding the words on that page again; no hidden coordinates. Look to
      be tuned once it runs. The day gives the day page a computed "read
      today: Smith 2020, 4 highlights, 1 question", nothing written into
      the day note; a pomodoro running on a task counts as it always does.
    - **Two kinds, two colours:** a highlight, and a question. A question
      is **never sent by marking it**: `q` opens the box with the quote
      attached so the actual question is typed; Enter asks, Esc leaves it
      waiting. Highlights carry no note by default; `n` notes the previous
      highlight (the last made this sitting, else the clicked or nearest
      one), typed in the margin and written under its quote.
    - **One chat per paper** (the student: "shared context makes more sense
      to me"), never one per highlight. The agent's pane turns between the
      **highlight list** and **the paper's chat**: Enter on a row goes to
      the chat with that highlight attached, Esc back to the list. Above
      the list a strip like the dashboard's course strip — all, highlights,
      questions (waiting first) — so "go through my questions" opens on
      it; `Ctrl+Enter` asks every waiting one together. In the chat's box
      `^` lists the highlights to attach (as `@` lists projects), and
      `Space` on rows keeps several. The agent sees the reading note and
      what is attached with every question, and reads the whole paper when
      the question is about the paper ("summarise it", "the main
      concepts"). Its answers stay in the chat, never in the person's
      note; an answered question is marked on the page.
    - **Private:** PDFs in the private folders of the config
      (`human/Personal` first: the bank statements) open and read, but
      marking and asking are off and the pane says why.
    - **Keys** follow the page's own: the PDF in the middle, `Ctrl+2`
      there swaps PDF ↔ its reading note (as note ↔ dashboard); `Ctrl+3`
      the agent's pane, day's chat ↔ this paper's; `Alt+←/→` between them;
      `↑↓ Enter Space Del` in the list as in the dashboard; `?` the keys.
      New, PDF only: `m` highlight, `q` question, `n` note, on a clicked
      highlight `m`/`q` switch its kind and `x`/Del/Backspace remove it,
      `i` inverted pages (off by default, kept per paper). Mouse selects;
      keyboard selection waits.
    - **From the survey of other tools** (2026-11-15: Zotero and its AI
      plugins, Readwise Reader, NotebookLM, Acrobat, SciSpace, Elicit,
      Semantic Reader, MarginNote, LiquidText, Sioyek, PDF++, Hypothesis).
      In line: one chat per paper, attaching chosen passages, the PDF
      untouched. Unusual: markdown as the only store (the field's first
      complaint is annotations locked in a database), anchoring by words,
      the waiting question, "read today". Taken in:
      (a) the agent's answers **cite the words and page**, and the page
      finds and flashes them (passing, never saved), as every other tool
      does; (b) an attached highlight takes **its page's text** along,
      unseen, so terms defined near it come too; (c) **re-finding** is made
      sturdy: the words are matched loosely (hyphens, ligatures, spaces), a
      few words around them are written only when the phrase is not unique
      on its page, the pages either side are searched when it moved, and a
      highlight that cannot be placed is listed as such, never lost
      silently (Hypothesis measured 27% orphans on the web); (d) asking all
      waiting questions together is answered **question by question**, so
      each is marked answered. Later: keyboard selection by a focused
      paragraph (Readwise's arrows and H), a chat across a project's
      readings, a layer of the agent's own highlights.
    - **Order:** (1) highlights and questions drawn and kept in the reading
      note, `n`, the project, removal, re-finding (c) — *built 2026-11-15*
      (the project's tag offered on a first mark too, the same day:
      `docs/files.md`, "A paper's project"); (2) the
      paper's chat with (a), (b), (d), the list and its strip, `^`, the
      private folders — *built 2026-11-15* (docs/files.md, "The paper's
      room"); found in use the same day and fixed: a touchpad drag selected
      nothing, marks drew with no size, overlaps drew darker, the text read
      too small (now 1.8× the note's measure, fitted by its text); and the
      list opens on "the whole paper", to chat with it unattached;
      (3) — *built 2026-11-15* — "read today" on the day
      page, and a task line linking a PDF opens it where it was left;
      (4) inverted pages — *built 2026-11-15*, in the theme's colours; (5) **OCR** — *built 2026-11-15*: `r` reads a scan into a copy with
      words, in the state folder (docs/files.md, "A scan read").
    - **Telling a highlight from a question** is the person's choice at the
      moment of marking (`m` or `q`, switchable after): to be tried and
      felt in use before anything cleverer. The agent marking passages
      that answer a question is not part of this.
    Mockups: the session's scratchpad (`reader-mockups.html`,
    `reader-b-variants.html`), not kept.

*Item 16: built, in the record below.*

17. **Two page-test failures, parked for 2026-11-16** (the student: "park
    those errors for us to address tomorrow"). Found while fixing the lost
    anchors (`e316130`: a store gone while the check read it stripped the
    `^dN` off every note not open; "four kinds arrive as rows" was its
    knock-on). Still open:
    - **"another proposal"** — *still open 2026-11-16*, not caught in 25
      tries; waits for its next failure to say what the check saw. About
      one full run in fifteen before the
      fix, none in 25 tries since: "essay outline" (`^d18`), reopened and
      seen to stay open by the check, is cancelled again before 12e, so the
      planner's first proposal goes to "read the paper", whose declined
      tomorrow then leaves nothing new. The page test now sets
      `LONGHAND_CHECK_LOG`, and this check's failure prints every
      cancellation the check made and what it read: start there.
    - **"a line written a moment before is on it"** — once in ten runs: a
      line inserted and the dashboard opened at once, the row missing.
      *2026-11-16:* not caught in 30 tries of the same steps alone (it came
      after the zoom checks, a matter of timing). Closed the one window
      found: a save landing after a list read began went unread unless the
      read had waited for it — now, while the dashboard shows, every save
      that lands reads the list again. And the page keeps its last twelve
      list reads (`tasksTrace`: asked or read, pending, saving, queued), which
      this check's failure prints, with whether the line was on disk.
      Two full runs clean since.
18. **Hover a paper to have it explained** (2026-11-16, the student: "even
    though it was mentioned on page 1, by page 6 I will have forgotten
    it"). Follows item 15's reader. Two kinds, in this order:
    - ~~**Acronyms first.**~~ *built 2026-11-16* (`docs/files.md`,
      "Acronyms, hovered"; `longhand-read acronyms`,
      `tests/test_acronyms.py`, live checks in `tests/page/run.py`).
      Hovering one shows what it stands for and its page; a click or Enter
      goes there, lit a moment, and the page's back key (`Ctrl+[`, not
      Alt+←, which moves between panes) returns. Found with no model by
      Schwartz–Hearst, plus a list of abbreviations as IEEE papers print
      them, and two checks found on the thesis papers (no dot in a short
      form; the long form's words start with its letters, the last aside).
      One never spelled out says so, and Enter asks the paper's chat, as a
      guess. The keyboard's key, decided while building: `a` lists the
      paper's acronyms, narrowing as typed, every one underlined on the
      pages while it is open. Tried on eleven papers in the thesis
      folders: right on the English ones; the German one finds few, its
      long forms being compound words.
    - ~~**A question's answer, hovered**~~ *built 2026-11-16* (asked the
      same evening; `docs/files.md`, "A question's answer, hovered";
      `Answers.js`, `tests/tst_answers.qml`, live checks). Assessed first:
      marked questions now; questions asked freely in the chat have no
      place on the page but the passages the agent quoted, which would
      come with the agent's own layer of highlights (item 15, "Later") —
      not until hovering answers is seen in use.
    - **Then the argument, wired.** Passages tied together (claim →
      evidence → conclusion, "this answers that") so how the paper builds
      up can be seen. Needs a grilling first: who draws the wires (the
      person, with the agent proposing — the human drives); what a wire is
      in the reading note (a link between two quotes, markdown only, no
      hidden store); where it is seen (lines in the margin between
      highlights, or a map in the agent's pane); whether highlights are
      the only ends or any passage. Item 15's "a layer of the agent's own
      highlights" is close and may come with it.
19. **Reaching a project from the keyboard** (2026-11-16, the student:
    "this is not good at the moment"; to be made much better, not
    tweaked). Today, from the calendar, #thesis takes Tab three times (the
    day's deadlines, READ, the projects) and then ↓ six times: the walk
    grows with every list the sidebar gains, and the project used most
    sits last. Candidates, to grill and mock up before building:
    - **Type to go:** in the sidebar, typing letters picks the project
      whose tag or name starts with them ("th" → #thesis, Enter opens),
      with no field to open first.
    - **A key per project,** shown by Hold Ctrl (item 11's F): a number or
      the tag's first letter, so #thesis is two keys from anywhere.
    - **The switcher (`Ctrl+O`),** already designed in
      `docs/keys-proposal.md` and waiting: "#th" Enter from anywhere,
      not only the sidebar.
    - **Smaller walks:** Shift+Tab from the calendar straight to the
      projects; the projects ordered by use or by what is next, not as
      written; the sidebar remembering the last list and row.
    Needs: which of these is the one way (one key, one action), and
    whether the walk itself stays. Measured by keys pressed from the
    calendar to #thesis: ten today (3 Tab, 6 ↓, Enter).
    - **One walk under the calendar** (2026-11-17, the student: "I would
      expect the rest to be navigated through arrows"): Tab only leaves
      the calendar, whose arrows are the days; below it the deadlines,
      READ and the projects are one list for ↑↓.
    **Built, all five, 2026-11-17** (the student: "build all of them"),
    not yet grilled to one way; the usage log says which is used (`reach`
    with `walk`, `type`, `key`, `switcher`). Decided while building:
    - **The walk:** ↓ at a list's end goes on into the next, ↑ back; ↑ at
      the top stops (the calendar is left and come back to by Tab, so ↑
      held never starts moving days). Tab and Shift+Tab skip a list (past
      the ends: the calendar); Home the first row, End the last project;
      Esc and ← back to the calendar. Shift+Tab in the calendar goes
      straight to the projects.
    - **Type to go starts with `#`** ("#th" Enter), not bare letters: the
      lists' letters are keys (j k s p, the calendar's t) and #thesis
      starts with t. `#` is the switcher's "#th" too. **Putting the tag
      moved from `#` to `T`** ("puts the tag"; used once in the log).
      Matches dim the rest; ↑↓ step through the matches; Esc or Backspace
      past the `#` stops where it is.
    - **A key per project is `Alt+1…9`,** global, as a browser's Alt+digit
      goes to its tab; Hold Ctrl shows each on its row, and the switcher
      names it beside each match. One chord from anywhere.
    - **The switcher (`Ctrl+O`)** is built for projects only: Enter its
      notes, Shift+Enter its page. Notes, tasks and actions (the "find
      anything" of keys-proposal.md) and the `/` menu are still a task.
      (*2026-12-09, the review:* empty, it lists the notes and papers
      opened last under the projects, kept in `page.json`; `@` lists the
      note's headings to jump to; `Ctrl+Shift+O` offers the last `?`
      words again, selected; "+N more" when rows were cut; the theme, a
      new project and what's new are among its views, and Word, docx and
      Overleaf find the export. A `?` hit's `Alt+Enter` keeps its line.)
    - **The order is by use:** the projects reached most in the last four
      weeks first (`projects-used.json` in the state folder), ties as the
      runner lists them (soonest session). It moves when the sidebar
      opens, never under the keys; counted over weeks so the Alt+digits
      move slowly. Before anything is counted it is the old order.
    - **The sidebar opened again comes back to the row it was left on**
      (a project by its tag; a deadline or paper while the day is the
      same). Esc to the calendar forgets it, and a click on the date asks
      for the calendar.
    Measured again: from the calendar, #thesis is `#` `t` `h` Enter (4),
    Shift+Tab then ↓ to it and Enter, or Alt+its number (1) from anywhere.
    Open: whether one of these should be the only way, once the log has
    a few weeks.
    - **The sidebar's foot** (2026-11-17, the student: "really
      conflicting"): with more projects than fit, the lists ran under the
      foot and the four-line key hint was drawn over "time files today
      keys settings". Now the calendar and its lists (and a project's
      view) scroll, following the keys, faded where more is beyond; the
      keys' hint is pinned above the foot, at most three keys for where
      you are and `?` for every key, broken only between keys, shown
      while the sidebar has the keys (Files and a project's view too);
      a hairline keeps what scrolls apart from the foot that stays.
    - **Find by typing, and the foot in one row** (2026-11-22, the
      student: "easier to make searches while typing, instead of first
      having to press tab and then #"; the foot's two rows of words "not
      a great experience"). Any letter in the calendar or its lists finds
      a project; a find box stands where the PROJECTS heading was, with
      the letters, a caret and "2 of 7"; only the matches are listed, the
      best first; Enter its notes, Shift+Enter a section, Ctrl+Enter its
      tag (as Shift- and Ctrl-click), and letters nothing has offer
      "+ new project" with the name in. The lists' letters moved for it:
      s and t to Shift+Enter and Ctrl+Enter, p and w to Alt+P and Alt+W
      (bare inside a project), j k to the arrows, the calendar's t to
      Home. The hint is drawn as key caps; the foot is one row, a
      time | files switch and today, dashboard, keys and settings as
      icons (as words they did not fit). Chosen from two looks shot in
      the page (the other: the box at the top, the calendar stepping
      aside while typing). Shift+Tab, reported as not acting like Tab:
      real Shift+Tab presses in a private Hyprland walked the lists
      backwards exactly; the usage log never counted a Shift+Tab, though,
      so the keys may lose their Shift on the way through fcitx5. Open.

*Items 20 and 21: built, in the record below.*

22. **The agent's chat: stop a request, rewind to an earlier turn**
    (2026-11-17, the student: "agent chat with the ability to stop the
    request, rewind the chat to an earlier state (rewinding the state of
    the pdf as well, not sure what would happen to the highlights,
    though)"). Parked, not designed. Today a message once sent runs to its
    end: nothing in the pane or in `longhand-agent` stops a run, and a
    conversation (the day's, a block's, a paper's room) only grows.
    - ~~**Stop:**~~ *built 2026-11-18*: Esc in the chat's box while the
      agent thinks, or a click on the square at the box's end (as a send
      button turns into one in the chat apps, drawn the page's way: flat,
      dim, the accent under the pointer; the empty box says "Esc stops"),
      ends the run. "thinking" says how long, and is seen for 0.7 s at
      least. The page
      sends SIGTERM; `longhand-agent` takes it as a stop for the commands
      that call a model (run, chat, day, note, talk, plan): the model's
      process group is ended (`run_child`), the run is logged as
      `stopped`, no turn is written, and the session stays as it was; a
      message still queued is taken out. What was sent goes back in the
      box. Any other command still dies on SIGTERM at once. Every pane:
      the day's, a note's, a paper's, a block's, a task's. Tests:
      `tests/test_claude_route.py` (a slow Claude Code stopped, nothing
      left running), the live check in `tests/page/run.py` (11h);
      screenshots `tests/page/shots.py --scene stop`, in the vault's
      `projects/longhand/ux-evidence/`. Left as designed: a stopped run
      drops what was answered so far (Claude Code and opencode answer
      whole, not as a stream the page shows).
    - **Rewind:** pick an earlier turn and go back to it; the turns after
      it are dropped (or kept aside to come back to), and the box holds
      that message again to edit and resend.
    - **The PDF rewound with it,** in a paper's room: back to where the
      paper stood at that turn — the page it was on, the marks attached.
    - **Open: the highlights.** The marks live in the reading note, which
      is the person's own writing, so a rewind that deletes the
      highlights and questions made since that turn would undo the
      person's work, not the agent's. Options to grill: the marks are
      never rewound (only the chat and where the PDF was); or they are,
      but only after asking, listing what would go; or a question asked
      after that turn goes back to waiting (its answer was in the dropped
      turns) while the highlights stay. The same for a block's or the
      day's chat: a proposal done after that turn stays done.

23. **One conversation with the agent** (2026-11-18, grilled with the
    student; the UX evaluation's F8, six places to talk; the design is
    `docs/agent.md`, "One conversation"). One continuous conversation in
    the agent's pane, in place of the day's, a block's, a task's, a
    note's, a paper's and the planner's. What a message is about is a row
    of chips above the box, seen before sending and removable: what the
    student is looking at attaches itself, `@` adds a task, a note or a
    paper. Two views: "about this" (the turns that mention the thing the
    student is on) and "everything" (by time, grouped by subject, folded).
    The agent is given, with each message, the earlier turns about its
    subjects, whatever the day or the machine: the answer to "it
    forgets". It reverses "one conversation per task" (2026-10-20) and
    "two tasks never share one conversation" (2026-11-03), and gives the
    agent a read-only tool. Slices, each installed on both machines:
    1. ~~One store and one memory~~ *built 2026-11-18*: `agent/convo.py`,
       a log a machine in the vault (`conversation/<host>.jsonl`), the
       old conversations merged in (248 turns, 92 the student's), and
       with every message what was said elsewhere about its subjects and
       elsewhere today (`convo_memory`), in place of the uneven sharing
       before. `longhand-agent conversation` says how it stands. Each
       place still keeps and shows its own turns; the screens read the
       log from slice 2. `tests/test_convo.py`. Watch: does a payload's
       "Elsewhere in your one conversation" section stay short and to
       the point (it is logged with every message), and does the agent
       use it without answering it?
    2. The pane, reading the one store: chips, the two views, Ctrl+Enter
       and C opening it, the margin's chat retired, the gutter bar kept.
       No new key. *The first part built 2026-11-18* over the places as
       they are (`docs/agent.md` says each piece): chips above the day's
       box (`Chips.qml`; the task looked at attaches itself, `@` adds
       blocks and open tasks of other days, `day --refs`); "everything"
       (earlier days and today's other chats folded to a line each,
       `FoldLine.qml`, `conversation --view`); "about this" (a task's or
       a block's chat with what was said about it elsewhere,
       `conversation --elsewhere`). The same day: any block under the
       cursor attaches itself, a paragraph too; `@` adds notes and papers
       the agent may see (never a private one). The rest, built after
       slice 4: `Turn.qml` draws a turn in every pane; "about this" is one
       stream with what was said elsewhere, read from the log; `@` and
       chips in a task's or a block's chat. Each place's store stays, by
       the student's choice. Watch:
       is the automatic chip right (how often `chip auto-removed` in the
       usage log), and are the folded lines read or scrolled past?
    3. ~~One voice~~ *built 2026-11-18*: one agent (`longhand-day.md`)
       answers a block's and a task's chat and a talk about a proposal;
       the margin's own agent keeps the passes the page starts unasked,
       the planner its planning. The morning line is a turn in its place;
       what planning proposed is a line of "everything". A deadline is
       moved from the task's chat only, for now (slice 4). Watch: does a
       task's chat stay as quick and as sure with the bigger context,
       and is the move by number still right (eval
       `day-chat-move-themenvorschlag`)?
    4. ~~The new actions from anywhere~~ *built 2026-11-18*: from any
       chat, a task added (a card, into today's note under its course), a
       deadline moved by its number (a card, undone to the day it had), a
       box ticked or reopened when asked (done at once, one key undoes
       it), something opened (at once), a document filed; a note's and a
       paper's chat propose and file too. Watch: is "done at once" right
       for a tick, or does it ever tick the wrong box (how often a told
       `done` is undone, in the ledger)?
    5. ~~The read tool~~ *built 2026-11-18* as the lookup loop that was
       there (the student's choice over a tool the model calls itself):
       four rounds a message, lookups in talks about a proposal, what was
       looked up said under every answer. After the UX evaluation's re-run
       (vault, `projects/longhand/ux-evaluation-2026-11-18-rerun.md`): what
       waits above 3 a course is set aside, the newest staying
       (`trim_to_budget`; 14 on the real list); task names, not numbers, in
       the move cards; no chat line under a done row; what was left out
       said in the student's words. A document the student filed (its
       row accepted, or asked for in a chat) can be put back: Ctrl+Z on
       the dashboard right after, "put it back" under a chat's answer,
       `longhand-agent proposal undo --id N` for any; it goes back where it
       came from, never over another file, and is not offered again (found
       2026-11-18: one filed by a key pressed in passing, with no way back).
       Watch: does it look things up
       when it should (the day's chat did twice in 13 answers), and does
       a fourth round ever help?
    To watch once it is in use, read at the check-in two weeks after
    slice 2: the check-in's practical score before and after; messages a
    week, against about 110 over the month before; how often an automatic
    chip is removed; how often "everything" is opened. All four in the
    usage log.
24. **What the day's chat of 2026-11-19 lacked** (the student: "many pain
    points that I wish the agent had immediately"; `docs/agent.md`, "The
    day's chat of 2026-11-19"). *Built that day:* a late box moved when
    asked; no PDF filed twice anywhere in the vault; a paper filed as
    "Surname Year Title"; a project's `Docs:` line naming its folder
    (#thesis → its literature folder); papers in Downloads shown when the
    message is about them; the automatic chip said to be one; the manual
    saying where chats are kept. Watch: how often a filed paper's name is
    wrong (first author or year), and whether a paper the vault holds in
    another version (other bytes) still slips through. *Open:* renaming or
    trashing a filed document when asked ("rename those files", "delete
    that one" were both refused); it needs the student's word on whether
    a chat may trash at once, as it files at once.
25. **A second UX assessment, and its roadmap built in a day** (2026-11-20:
    the student had Gemini 4 Neon assess the page and build what it found;
    its assessment, the two explorations it drew and their pictures are in
    the vault, `projects/longhand/ux-assessment-gemini-2026-11-20.md`,
    `ux-p1-explorations-gemini-2026-11-20.md` and `ux-evidence/2026-11-20-*`).
    *Built that day, in four commits:* its P0 (status on the dashboard,
    sheets that scroll, undo and the clipboard in the note, side panes that
    take turns under ~970 px, a stopped message given back whole, a second
    round's error said); its P1 (one date reader with a preview and "due?" /
    "do on?", the agent's phases while it works and a "saw" link, the
    switcher finding notes, papers and views and `?` searching every note,
    cards with accept / decline / undo — option A of three — and the PDF's
    selection pill, foot and `g` — option A of three —, AA contrast, a setup
    card); its P2 (clickable references, a one-line foot under the day's
    chat, Export's buttons, `tools/install` and `tools/doctor`). **Three
    things it changed that were stances before:** a click on a card focuses
    it and no longer accepts; the pointer follows pane changes only unless
    told otherwise (it was every selection); a narrow window closes the
    other side pane rather than narrowing the note.
    *Reviewed and mended the same day* (branch `fix/after-gemini-ux`): dim
    and faint had come out one grey — faint stays at 4.5:1 and dim sits a
    step above it (`Theme.dimTarget`); a failed run's reason was lost when
    another run waited; a block card's decline is kept by the runner
    (`accept --decline`) and a task chat's decline link does something; the
    doctor counts a bar widget as switched on; the new labels in the page's
    lowercase; no key named in a hint that the keys sheet can move.
    Watch: whether secondary text now reads too bright (it is the theme's
    `light_foreground` on Birnbaum); whether cards are still accepted as
    readily without the click; whether `?` in the switcher replaces Obsidian's
    search. *Not covered:* the cards', the PDF foot's and Export's new parts
    have no checks of their own in the live suite yet.
26. **The days before, one chat; the agent looks back itself** (2026-11-21,
    the student: "I don't get what is the use of this"). The fourteen
    folded day lines above today's chat ("Tue 17 Nov · 5 subjects · 48
    turns", opened four times in three days) had drifted from item 23's
    "one conversation, continuous, with a divider between days". Four
    looks drawn (`docs/explorations/chat-history/`); A chosen. *Built:*
    the last three days drawn whole above today's, a rule a day, their
    other places a line each, three more on scrolling up (display only:
    today's session starts fresh); an earlier answer can be replied to;
    `recall`, a third lookup beside search and read, so the agent fetches
    what the student points back at ("like we said yesterday") instead of
    guessing from the briefs; every payload says today's date; three eval
    cases (`day-recall-*`). Then, the same day: a new day opens blank at
    today's rule, the days before above, out of sight (it opened "too busy
    for a new day"); today's whole chat lost its "EVERYTHING · TODAY"
    header. ~~*Next, by the student's word:* understand the threads~~
    *grilled 2026-12-01: item 28.* Details in `docs/agent.md`, "The days before, one chat". *Watch:* whether the rule needs words after all ("a fresh
    start…" was declined for now); whether the agent recalls when it
    should and only then (the evals, then the usage log's
    `history-more` and the answers' "looked back" lines).

27. **Installing, for anyone** (2026-11-29, the student: "is there an
    installer so it is super easy to get it running?"). The assessment and
    the plan are in `docs/install.md`. *Built:* the first run: the page asks
    where the notes are (Obsidian's own list of vaults, a new folder, or a
    path) and which model answers (Claude Code, Codex or opencode, or not
    now), and writes the config (`longhand-agent setup`, `SetupSheet.qml`);
    `"model": "none"` keeps the agent off; `tools/install` switches the
    plugins on in `shell.json` and opens the page; the doctor lists optional
    tools as features to add. Then (the same day) the four gaps it left: the
    model chosen or changed later from Settings → The agent (the sheet's
    model question again; `setup model` changes only the model in
    `config.json`, a copy kept, and from none makes what the agent needs);
    the first run checked on Windows and macOS in CI (it passed as it was);
    Claude Code and opencode signed in from the page (the browser; a
    terminal for opencode's provider picker); Tab completing a typed path,
    and the system's folder picker on a Mac and Windows. Then the
    onboarding pass (same day): a fresh install passes its doctor; on a
    first run the page's keys stay out of the sheet; a typed path is looked
    at first (and offered to be made); a sign-in stopped stops its program
    and one that fails says why; R looks again; the sheet scrolls; "no
    model" is no longer said as "private"; macOS asks about notifications
    after the first run. Then installs that work everywhere (same day): the
    bar widgets put in the bar, not only in `plugins[]`; README's steps for
    each system; Windows' Python checked, its sign-in script with a BOM,
    its uninstall removing itself, a failed launch said; uv's own Python on
    a Mac; Linux without Omarchy told so; the themed icon kept; and every
    install ending with how to open Longhand again. Then keeping it
    working (same day): `longhand update` and `longhand uninstall` in the
    same words on all three systems (Omarchy's uninstall gives the page's
    Hyprland keys back), and a fresh install, update and uninstall run in
    CI on each. Then other Linux desktops (same day): GNOME, KDE and Sway
    get the page in the PySide6 host, installed by `tools/install` with an
    app menu entry, the session's start and a tray, the overlay full
    screen, and the keys bound in the desktop's own settings
    (`linux/README.md`). Then the one-line install (same day): `curl … |
    sh` on macOS and Linux and `irm … | iex` on Windows fetch the newest
    GitHub release into a folder of their own, get uv (and its Python)
    where needed and run `tools/install`; run again, or `longhand update` on
    that copy, they swap in the newest release, its Python kept.
    *Next:* the first release, then signed downloads. (*2026-12-09:* the
    first release was v0.1.0, 2026-11-29; signed downloads wait,
    `docs/install.md` → Next.) *2026-12-09, the setup and host audit:* the
    notes folder changed in Settings taken at once, a moved one asked
    for; a model program off PATH found at run time; Quit (Ctrl+Q) where
    Longhand is a program of its own; `--version`, `doctor --summary`;
    the doctor's sign-ins and PATH; an unanswering Longhand said; "not
    now" a deferral. The Mac's seal opening its menu on a left click: not
    built, on purpose (`macos/README.md`, menu bar: a click is the item's
    own; the Dock's menu and Cmd+Q quit).

28. **One chat, a paper's room, and sittings** (2026-12-01, the student:
    "I am confused" by the chats; the design is `docs/agent.md`, "One chat,
    a paper's room, and sittings"). Seven chat screens in two components
    over one log; since the chips, 85 messages in papers' chats, 26 in
    today's, 3 in blocks' and tasks'. Decided: one chat for everything but
    a paper and a task's space; each of those only while it is open, its
    turns never drawn in the one chat; a private note has no chat and cannot be
    mentioned, no agent access at all (reversing 2026-10-27 and
    2026-11-18); the keys that opened a block's chat attach a chip instead. A
    new sitting after an hour without a turn opens the pane clean, the
    earlier sittings above, reached by scrolling up, nothing hidden; only
    the screen starts fresh, the model's session stays one a day; the
    morning line stays a turn, for now. Slices: (1) sittings; (2) a
    paper's and a task's turns out of the one chat; (3) keys attach chips,
    a block's chat retires; (4) a Files note a chip, a private note's chat
    removed, a day before the horizon a chip attached on purpose (a
    switch beside the horizon in Settings, on by default, lets a new
    user say never). *All four built 2026-12-01* (`8798767`). *Watch:* is an hour the right
    gap; is the pane scrolled up past a sitting's rule; does the morning
    line crowd a clean sitting.

*Item 29: built, in the record below.*

30. **A heavy week on the board, what is left** (2026-12-09, the UX audit
    of the agent and the dashboard; its first part built the same day:
    `Alt+T` brings every late do-on day to today in one undo, today,
    tomorrow and next week a click under a date field, a title cut on a
    card whole on hover). Waiting: *stepping the board a week on* —
    `Next.byWeek` draws seven days from today (`N`); an offset of whole
    weeks would start the bands there, what is late staying in today only
    at offset 0, on two keys beside `dashFold`/`dashUnfold`, the first
    day's date in the heading. *Dragging a card* onto a day sets its ⏳
    (`editTask(t, "when", iso)`), onto Unplanned takes it off, `Ctrl+Z` as
    for the keys; a `DragHandler` on `WeekBoard`'s Card, a `DropArea` on
    each column and the rail; the agent's rows, copies (`ghost`) and a
    private box not dragged. Needs: a week that is in fact heavy, to tell
    whether the keys are not enough.

31. **A paper added by its title** (2026-12-09, the widget audit: the
    add-paper card takes a DOI, an arXiv id or a link, never a title).
    Needs a search service (Crossref's `/works?query.bibliographic=`),
    and so far only the DOI goes to doi.org, on purpose
    (`docs/zotero.md`, "Adding a paper"). Five found, picked with ↑↓;
    Settings would say that the words typed go to Crossref. The rest of
    the audit (the PDF reader's foot, comments, tips, find, double click,
    contents; the peek; the Zotero and add-paper cards; the timer's undo;
    the deadlines popup's keys) ~~was open~~: built 2026-12-09
    (`docs/files.md`, "The reader's widgets, audited"; `docs/zotero.md`;
    `docs/navigation.md`, "The popups, once more").

Later, by the student's own word (2026-09-17: "explicitly later"):
**study mode** (14.8; the Anki hook of GitHub issue #7 belongs here — it
was closed with the pomodoro issues on 2026-10-17, reopen it when this
starts), **phone capture**, external reading; and from the old parked
list, analytics (`history`) and a daily counter.

### Not built, on purpose

Kept here (2026-10-19) so "what could we build next?" has its answer:
this list, with *Open, in order* above. Each says why it waits.

- **Settings for the rest of config.json** (2026-11-30, the settings
  page): the programs' paths (`claude`, `codex`, `opencode`, `runner`…),
  the daily notes' name format and template, `agentDir`, the planner's own
  model (`planModel`), `curriculum`, `projectsDir`. Each is set once, by
  someone who knows what it does, and a wrong one breaks the page or loses
  old notes; Settings → Advanced opens the file and says what is in it.
  The timer's lengths stay the timer's own (its plugin, `pomo`).

- **A block-selection mode on Esc** (Notion's: Esc selects the block,
  arrows move between blocks, Enter edits again; 2026-10-23): Esc is the
  only way out of the overlay, a mode would cost presses to leave, and
  Ctrl+A's second press, Ctrl+Shift+Up/Down, Alt+Up/Down and Ctrl+Enter
  already do what a block selection is for. Revisit if those prove short.
- **The note sheet's view in a file of its own** (2026-10-30, the split's
  fourth pass): the page's logic reaches its editor 159 times, so moving
  it would point all of them into another file, on the surface typed on
  all day, for a shorter file and no new test. Revisit if the editor's
  wiring is touched for another reason.
- **An offer over the box for words selected** ("↩ reply to “…”",
  2026-11-18, taken out 2026-11-22): it redrew its quote on every word
  dragged over and, appearing and going, moved the chat up and down under
  the pointer. The toolbar over the selection and Ctrl+R say the same.
  Revisit only as a fixed line that never changes the pane's height.
- **By design, not a gap:** the agent never rewords the person's boxes,
  never writes prose, and never raises its own autonomy (it may only
  suggest it, at 9 of the last 10 accepted).
- **How far does private go** (item 3 above) — a decision for the
  student, not a build: a dated box in a private note still binds, so its
  title and date reach the payload with the deadline store.
- **The agent's third tier** — the internet, tools for the agent — cuts
  against principle 3; a decision, not a build (item 2 above).
- **A fifth model route** (the OpenAI and Anthropic APIs, metered;
  `docs/agent.md`, "Reaching a model") — when one is wanted. Claude Code on
  the student's Claude plan (`claude-code/<model>`) was built 2026-11-17,
  Codex on the ChatGPT plan (`codex/<model>`) 2026-11-18, Google's
  Antigravity CLI on the Google AI Pro plan (`antigravity/<model>`)
  2026-11-19.
- **Autonomy per project** — per kind of action only, for now.
- **A count on the dashboard's seal** (asked 2026-12-09, the UX audit):
  the seal in the note's header never says that something waits
  (`docs/brand/README.md`); its hover says what it opens and its key, and
  the first day's welcome names that key.
- **Mermaid diagrams through Pele** (parked 2026-10-27, the student's call):
  no note in the vault has a diagram yet. Pele is written in a newer
  JavaScript than the engine inside Qt understands, so it would run through
  Node from a copy fetched from npm (pin a version at least two weeks old;
  it released almost daily in October 2026). Revisit when a note has a
  diagram.
- **The rest of the Page.qml split** (item 4): the note sheet's view (see
  above). The logic went into tested `.js` libraries and the one
  deadline-store reader (`Store.js`) was built, 2026-10-30. Install by
  symlink is out (Omarchy refuses symlinks).
- **A project as one continuous page** (item 5): its page is built,
  read-only (2026-11-16); editing in place is what waits.
- **Later, by the student's word:** see the paragraph above (study mode,
  phone capture, external reading, history, a daily counter).
- **Small gaps noticed while building (2026-10-18):**
  - ~~dotted dates ("12.11") are not read~~ *read since 2026-11-15* (item 16);
  - ~~scanned PDFs have no text~~ *read by OCR since 2026-11-15* (item 15,
    step 5: `r` in the reader);
  - ~~the installed `longhand.pomo` plugin is not in this repo and still has
    the bare `Color` fallback Qt 6.12 broke (only used without a bar)~~
    *wrong on both counts by 2026-11-25*: it is `plugin/` (copied as
    `longhand.pomo` by `tools/install-plugins`), and it names the shell's
    palette as `Commons.Color` since `3b36c66`.

### Built — to evaluate in use

No work unless they bite; each says what would tell. The first four came
from 2026-09/10 and still stand.

- **A document looked at before it is filed** (built 2026-12-10,
  docs/agent.md "The inbox is the Downloads folder"): the dashboard's foot
  says where the file is and what it is, the row quotes the page line that
  matched, Enter opens it in the page's reader with `E` to file and `D`
  to decline, the student's own exports are not proposed, and two that
  would share a name say which file they are. Not built: a picture of
  page 1 on the row. What would tell: `usage.tsv`'s `document open`
  against the filings answered, and whether a filing is still answered
  in another program, or declined after a look that the foot could have
  saved.

- **Find and replace, pictures pasted, the fuller right click** (built
  2026-12-09, the UX audit's editor items; docs/navigation.md "One find",
  docs/files.md "Images"). Replace is `Ctrl+Alt+F` (Ctrl+H is today's
  note) and replaces only a match that is the words themselves, never one
  across markers or behind a citation's label. A picture with no folder of
  Obsidian's set goes to `attachments` beside the note, where Obsidian's
  own default is the vault's top. What would tell: `usage.tsv`'s `find
  replace` / `replace-all` and `picture paste` / `drop`, and whether
  pictures end up where the vault keeps the rest of them.

- **The agent and the dashboard, by hand and by mouse** (built
  2026-12-09, the UX audit's agent-dashboard stream): no model chosen is
  a door to Settings → The agent → Model (Enter in the box opens it); a
  send arrow; a failed turn tried again, put back, or its error copied;
  "↓ latest"; copy an answer or its code (`Ctrl+Alt+C`); `Q` adds a task
  to today's note; the agent's asks about no day in the board's rail;
  What the agent may do in columns, `R` twice back to ask me; the first
  note's welcome names `# `, `[]`, `@` and `[@` (still gone with the first
  key: `docs/install.md`, "a first-day guide that stays", looked at and
  left). What would tell: `settings-at`, `dash-add`, `late-to-today` and
  `autonomy reset` in the usage log.

- **A wider page, its scroll bar at the edge** (built 2026-11-30, from "is
  the size of the main page appropriate? … the scroll bar feels too close
  to the text"): the measure 80 characters (it was 72, the top of what
  books settle on; notes are lists, and Obsidian and Notion hold about 85
  in 16 px type), the note's scroll bar at the middle's edge rather than
  against the column, and the wheel in the empty sides scrolls the note.
  Left on purpose: a "page width" setting (narrow, normal, wide, full).
  What would tell: whether 80 still reads as narrow after a week of notes
  — then the text size a step up first (the measure follows the type),
  and only if one width does not fit both prose and lists, the setting.

- **Settings as a page** (built 2026-11-30, from "make the settings page a
  great page"): the whole window (the sidebar steps aside), a rail of six
  sections with a find box (`Ctrl+F`, `/`), rows of a name, a line and a
  control (switches, choices, buttons), the sheets of their own drawn in the
  detail beside the rail, the agent's state read only once its section is
  looked at. New there: the week's first day, the text size, the writing
  and code fonts (a list of the faces installed), the papers' folder, the
  exports' name, look and folder, the model's effort and fallback
  (`setup set`, config.json), the languages, proposals on every machine,
  and the files behind them. ↑↓ still walk every row, the section following;
  Tab goes a section at a time. What would tell: `usage.tsv`'s
  `settings-section` and `settings-find` — whether the rail or the find box
  is how settings are reached, and whether ↓ crossing into the next section
  surprises (then ↑↓ would stop at a section's edge). The keys sheet stays
  one list (`Ctrl+/` anywhere, Settings → Keys): watch for a want of a
  read-only cheat sheet apart from where keys are moved.

- **The deadlines pass** (built 2026-11-28, the README's last part without
  a pass: a line that becomes a deadline, and stays one). What it found,
  with the notes, `usage.tsv` (34 bindings, none kept as words or undone)
  and the logs to go by: a third machine's first deadline had taken #1,
  and the logs folded it into "Master presentation" (done, graded 2) —
  numbers now come past the logs and a clash is undone by renumbering the
  later one (`docs/tasks.md`, "One number"); the store was repaired the
  same way. Dates: in so many days or weeks are owed by the day's end, not
  the minute typed; tonight, noon, midnight, a time before the day
  (`meeting at 10:00 tomorrow`, `5pm friday`, `at 5pm on friday`) and the
  European `9.30`, `21h`, `9h30` after one are read; "in 2 hours" stays
  words. A date meant but not read is lit as "not a date yet", said as the
  line is left, and Ctrl+D asks for it with its words in the box. The
  note's pill says what the dashboard says ("due today", "3 days late");
  the year shows wherever it is not this one, "due?" included, which also
  says what its keys do. A deletion found by the check offers Ctrl+Z only
  when the page's own edit made it; Ctrl+D outside a day's note says where
  deadlines live. To watch: whether "not a date yet" flickers too much
  while a time is typed; whether a day and month just gone by should read
  as overdue rather than next year's (left as is: a choice, not a bug);
  "for next class" (seen twice in the notes), which would need the
  timetable.
- **The mouse pass** (built 2026-11-25, from an outside review of the
  mouse on Windows, which held on Omarchy too: `docs/navigation.md`, "The
  mouse"; `docs/hints.md`, "D, kept everywhere"). Lists no longer pan
  under a drag and have a bar; Ctrl and the wheel zoom everywhere (no longer
  the sidebar's spaces); a right click gives the words' edits; what looked
  clickable is, what did not act no longer looks it; a press counts as the
  hand for the pointer. What would tell: whether the bars are ever dragged
  or only read, whether the edit menu is opened at all next to the keys
  (`edit-menu` in the usage log), whether Ctrl+wheel's zoom is used or
  only met by accident, and whether anyone missed the swipe-only spaces.
  A second pass the same day (the review read again) put the menu on every
  box and on dashboard rows, with keys of its own: what would tell is
  whether a row's menu is opened for rename or priority (`edit-menu`
  `dash`), and whether the scroll bars' line at rest reads as noise.

- **Another paper pointed at from a paper's chat** (built 2026-11-19, the
  student, reading Merk 2021 and wanting to bring in Moser 2026: "@ a
  different paper so I can mention it to the agent"). `@` in a paper's or
  a note's chat offers the other papers and notes the agent may see; the
  one picked travels as they read it — its project, their marks and notes,
  its text only when the agent asks (`docs/files.md`, "Another paper, by
  @"). What would tell: whether the answers use the marks of the paper
  pointed at, and whether a quote of it ever lands on the open paper's page
  instead. Not built: pointing at one mark of the other paper (`@Moser`
  then `^`), and a link kept between two marks in the reading notes — ask
  before building either. The name picked stays in the sentence, a link's
  colour, tied to its chip (built the same day, "The name stays in the
  sentence"); what would tell: whether the rules — Backspace gives back the
  `@`, an edit inside makes it words — ever take a name the student meant
  to keep, and whether the drawn colour ever sits off the box's own words.
  Tasks too (built 2026-12-03, the student, in a paper's chat: "I cannot
  mention (@) a task, is that so?"): `@` there and in a note's chat offers
  the open tasks of any day beside the papers, at least four papers kept
  in the list; the task travels as the day's chat sends it (`note --refs`
  with `{date, line}`), shown to the agent as a task of that day's note,
  never as the note's own block. What would tell: whether a task pointed
  at from a paper leads to answers that tie the reading to it.

- **A page showing another page's picture, on opening** (fixed
  2026-11-18, the student's screenshot: page 2's words under page 5's two
  questions, "page 5" in the foot). Not the marks: they were in place for
  page 5. Qt draws a page's picture asynchronously; restoring the place
  left and the fit to the text (whose span arrives after the PDF) asked
  twice, and the older drawing landed last. Each page shown is now drawn
  again once the view settles — after opening, a fit, a scroll
  (`PdfPane.redrawPages`). Not reproduced headless (the test PDF has one
  page): watch whether it comes back.
- **Replying to passages of the agent's** (built 2026-11-18, the student:
  "ability to answer what the agent tells me. Many answers at the same
  time … my first answer stays connected to the first passage"; redone the
  same evening as design A, after the first try lost a reply and had two
  boxes that looked alike). Select words in one of the agent's answers,
  Ctrl+R, or "reply" in a toolbar over the selection (the hover hints' darker
  paper, a faint edge, the word and its keycaps set apart; KeyCaps.qml),
  shown once the button is let go: the pane's one box becomes a
  reply to them — a bar inside it ("↩ replying to ② “…” × esc"), the label
  REPLY n OF n, keys that say "Enter attaches · Esc cancels", the passage
  lit and numbered in the answer; what the box held is set aside and comes
  back. Enter attaches it as a pill over the box (click: back in the box to
  change; ×: gone), the passage underlined with its number. Enter with no
  reply open sends the box's words, then each reply under its passage
  (`> …`); the agent takes them in turn (`with_passages`). The sent message
  carries its replies as pills over its words; a click goes back to the
  passage. The agent's answer to it is drawn in its parts (design A2, the
  student's pick over a quote that would grow under the pointer): what it
  says first, then each part under the student's reply with the pill's
  number, quoted as a mail reply quotes (C1: italic, dim, behind a faint
  rule, no fill, so it never reads as a message sent) (`Page.answerParts`, matched by the passage's
  words, else in order); under the pointer only colours change, a hint
  floats saying "you replied to “…”" and the passage lights in the earlier answer, nothing moving. `ChatField` (the bar), `ReplyPills.qml`, `ChatTurn` (the
  passage's marks), `Turn.qml`. Screenshots: vault
  `ux-evidence/2026-11-18-reply-*`. Watch: is attaching by Enter clear, and
  do the pills say enough of a reply?
- **How Longhand feels, once a week** (built 2026-11-18, the UX
  evaluation's F7: two ratings in five weeks, so nothing said whether the
  student was satisfied). The short User Experience Questionnaire (UEQ-S,
  Schrepp et al. 2017): eight pairs of words, seven steps each, scored
  -3..+3 as practical (the first four) and pleasant (the last four).
  `agent/checkin.py`, `longhand-agent checkin`, `CheckinSheet.qml`
  (Settings' fourth view). Never a pop-up: the dashboard says it is due in
  one quiet line, `F` or a click opens it, Settings has it too; skipping
  is the week's answer. Each machine writes a log of its own in the vault
  (`agents/longhand/checkins/<host>.jsonl`). The weeks so far are shown
  beside the agent's share of its proposals acted on that week (F1's
  measure). `tests/test_checkin.py`, a live check in `tests/page/run.py`,
  `tests/page/shots.py --scene checkin`. *What would tell:* is it
  answered most weeks, or skipped; and do the two numbers move with what
  is built.
- **A calmer dashboard** (built 2026-11-18, the UX evaluation's F4 and F5;
  before and after in the vault, `projects/longhand/ux-evidence/`, from
  `tests/page/shots.py --scene calm --order date`). By day, what was closed
  today waits folded in DONE TODAY after TODAY (it stood at full size among
  the open, one "3 days late"); a closed row has no day pill; a deadline's
  pill says "due …" beside the do-date's "do …"; a chat's last word is said
  under the first of the rows that share it, and a deadline the agent named
  by its number by its words ("its deadline", "“Title”"); a card no longer
  says "#61"; a band of rows with no day says no day (it said "Thu 1 Jan").
  *What would tell:* is DONE TODAY opened (`dash-fold` with `done` in the
  usage log), and does a tick that vanishes into it ever surprise.
- **One proposal ledger on two machines** (built 2026-11-18, `agent/psync.py`,
  the UX evaluation's F3): the deadlines' pattern — a log per machine in the
  vault, merged on each read of the list; the student's answer outranks a
  machine's settling; Downloads proposals stay local; ids in a slot per
  machine. Rehearsed on copies of both real ledgers: 272 of the Air's 291
  items turned out to be the same items as xmg's (the ledger had been copied
  once), 19 were its own and were renumbered; identical after two rounds; a
  quiet round writes nothing. Known limit: a card in a chat written on the
  Air before today that names one of those 19 by its old id points at xmg's
  item of that number. *What would tell:* an answer given on one machine
  seen settled on the other.
- **What waits on the student, kept small** (built 2026-11-18, after the UX
  evaluation in the vault, `projects/longhand/ux-evaluation-2026-11-18.md`:
  12–18 proposals a day, 9% acted on, 5% of questions answered). Unasked, a
  course has at most 3 items waiting (`plan.OPEN_PER_COURSE`); one over it
  is not recorded and comes back when there is room; a conversation is never
  held back. What waits 14 days unanswered expires (`plan.EXPIRE_DAYS`), and
  an expired document is not proposed again. On the real ledger it retired
  12 of 45 at once. With 2026-11-17's "stays put" (`28ef7bf`). *What would
  tell:* the share acted on, weekly, from `proposals.json` — 40% or more
  means the budget is right; a course whose real work never shows because
  it is full means 3 is too few.
- **A PDF's marks on the wrong page** (fixed 2026-11-17, `80bf949`, item
  15): a screenshot showed page 5's two questions over page 2's words and
  page 2's own marks missing. Never reproduced: the same path (opened on
  page 5, touchpad up to page 2) drew right, plain Qt and the real page,
  on a GPU. Taken to be the per-page layer (an offscreen texture) keeping
  the page before's marks when Qt handed its holder the next page; the
  layer is gone (`PdfMarks.paint`). *What would tell:* a mark seen on the
  wrong page again means the layer was not it — then look at whether the
  holder's `index`, its picture's `currentFrame` and the marks layer's
  `index` agree (a harness call listing the three per holder was used to
  look, 2026-11-17, and dropped).
- **Ctrl+F in a PDF** (built 2026-11-17, `longhand-read search`): does the
  loose match ever find what was not meant (inside words: "stress" finds
  "stressors", as a browser's does), does a capital making the case count
  surprise, does the find bar over the page's lower right hide the words
  being read, and is the list of every place read or only the count. Not
  built yet, worth it if finding leads to marking: `m`/`q` on the place
  shown, marking it (needs Qt's selection set from the code).
- **A thesis student's assessment** (2026-11-17, from the usage logs of both
  machines, the page photographed headless, and the real #thesis data):
  (1) *two machines, two stores* — the Air's check took xmg's `^d61–68` off
  three notes (restored from Syncthing's versions the same hour); the check
  now adopts a tag it never had, under its own id, and reserves every id a
  note holds (`pomo deadline add --id`, `pomo deadline reserve`;
  `tests/test_check.py`); (2) a box's priority and do-date are drawn in its
  pill, no longer as `⏫ ⏳ 2026-10-26` inside the words (`Rows.js`);
  (3) **the project's week** — `W` in the sidebar, `longhand-agent week`:
  coming up (the hand-in however far), done, written, read, files worked on,
  still open, questions to bring; the project's page opens with it, and its
  papers are named from a `.bib` in a subfolder. What would tell: is `W`
  opened before a supervisor meeting or a diary is due, and is `--write`
  used to hand one in.
- **The planner's word stays put** (2026-11-17): it was never told what was
  waiting on the student, so each plan asked again in new words and replaced
  the question on screen — 118 questions about 10 boxes, one 39 times, 6
  answered; 91 of 120 do-dates replaced. Now a question or steps keep their
  place for a week, a do-date until its day has gone by (`plan.stays`), and
  the payload carries `waiting_on_the_student`. Replayed over the real
  ledger's 75 runs: questions 118 → 19, do-dates 120 → 42, steps 32 → 4.
  What would tell: do more questions get answered, and fewer go stale.
  Then the prompt (b13964a004): told what `waiting_on_the_student` is and
  never to ask or propose again about those boxes; a case from the real 10
  Nov plan that re-asked (`plan-2026-11-10-waiting-questions`, rule
  `no_ask_about`); 5/5 plan and 2/2 talk cases pass on gpt-6.1-sol. Install
  now gates each prompt on its own, so the day prompt still failing keeps
  its installed version without holding the planner back. The dashboard's
  footer is seven keys, the rest in `?`.
- **One store on two machines** (2026-11-17, the student's pick): grades,
  hides, true done times and deadlines with no line lived on one machine
  only. Now each machine logs its store's changes, field by field, into its
  own file in the vault (`agents/longhand/deadlines/<host>.jsonl`), and the
  check brings its store to the newest value of each field across the logs
  (`agent/dsync.py`, `pomo deadline put`); a first run writes the store as a
  seed, settled the same on every machine (done over open, the earliest done
  time, a grade over none). Rehearsed on copies of both real stores: identical
  after two rounds, no note touched. `tests/test_dsync.py`. Known limit: a
  change is stamped when the check sees it, not when it was made, so two
  edits of one field on two machines between checks go to the later check.

- **Export from a deadline** (built 2026-11-04, item 13's third slice):
  - Does it find the right section (`export` `deadline`), or is ← → needed?
  - Is the "already made into a PDF" warning enough to stop last week's
    diary going in under this week's name?
- **Export, the sheet** (built 2026-11-04, item 13's second slice):
  - Is it opened with the cursor in the section (`export` `section`) or
    with a selection (`export` `selection`)?
  - Are blocks ticked in or out, or is what starts in always right?
  - Is the title written over, and to what — the deadline's name?
- **Export, the command** (built 2026-11-04, item 13's first slice):
  - Is the diary handed in from it each week, or from Obsidian?
  - Does the iA Writer face read as a deliverable, or does a hand-in want
    a serif (`export.font`)?
  - Is an omarchy-look PDF ever made, and for what?

- **The course strip** (built 2026-11-03, `plugin-page/Next.js`
  `narrowed` and `courses`; the dashboard's keys in `docs/keys.md`):
  - Is it used, and which way in: `strip` `search` / `chips` / `unfold`
    and `dash-order` in the usage log?
  - Showing each course as the cursor lands on it: does the list flash too
    much on the way to the fifth chip, so that applying on Enter would be
    better?
  - Space keeps a course before the next Space can add one (found writing
    its test: moving shows only the course under the cursor). Understood
    without the hint line?
  - Chips name a course by its tag (`respro`): readable, or does a course
    want a short name in the curriculum?
  - The courses picked and the order are kept between visits (page.json):
    welcome, or does a narrowed list surprise the next time?
  - Words match a course's name too ("seminar" is the whole seminar):
    useful, or noise?
  - The agent's chip (2026-11-14) sits among the filters but is not one:
    a click goes to the next thing it asks, as `N`. Is it clicked expecting
    a list of only the agent's rows? And is "done today", no longer
    counted, missed?
- **The date bands, folded** (built 2026-11-03, `plugin-page/Next.js`
  `byDate`, `bands` and `bandOpen`): by date is now where the dashboard
  opens, in bands that narrow as they come near (late, today, this week,
  next week, the rest of the month, a band a month, no day yet); the near
  ones open, the far ones folded with their count and what comes first.
  ←/→ (h/l) fold and open, Shift with them collapse or expand all, and
  "expand all · collapse all" above the list.
  - Is folding used, and how: `dash-fold` `open` / `shut` / `all open` /
    `all shut` in the usage log?
  - A folded band's "next:" line: enough to leave the month shut?
  - Are day labels inside the near bands wanted (designed as option B,
    not built): do two items on one day read as one?
  - Today said with "nothing due" when it is empty: reassuring, or a line
    to skip?
  - Collapse all keeps folding the near bands on later days (it sets
    every band, `*`): wanted, or should this week and next always open?
- **The orders named, and by day** (built 2026-11-15, `Dashboard.qml`
  `orderRow`, `Next.js` `byDate`): "by date ▾" hid two orders behind a menu
  and never said which date; now "order  day · kind · course" sits above
  the list, the one shown underlined, each with a tip, and a click picks
  one. By day, a deadline goes on its line's ⏳ when it has one, else on its
  📅 (it went on its 📅 always, so a deadline worked on tomorrow but due
  next month sat in next month).
  - Are the other orders clicked now, or is by day all that is used
    (`dash-order` in the usage log)?
  - "kind" for what was "what it asks": read without its tip?
  - A deadline put on its ⏳ day, its 📅 far off: does the row's outlined
    due pill say enough, or is the deadline missed?
- **Chat on a task** (built 2026-10-28, `docs/keys-proposal.md`, slice 1):
  - Is a task's chat opened from the dashboard now (`talk` `task` in the
    usage log; `talk` and a kind for a proposal's)?
  - Ctrl+Enter on a block with no sign opens its chat (`chat` / `open` in
    the usage log): do those chats get a first message, or are they opened
    and left?
  - Does "chat c" on the selected row read as a control, and is it found
    without the hint line?
  - The row's gutter bar and last line (slice 2, same day): is an unread
    reply noticed from the dashboard, and is the last line worth its
    height on the selected row?
  - Panes by number (slice 3, same day): do Ctrl+1/2/3 replace the
    brackets in the hand, and is "press it again to switch" found? Is
    Ctrl+| (Ctrl+Shift+\) reached for, or the seal clicked instead
    (`seal` in the usage log)?
  - One history (slice 4, same day): is back used beyond links (`link`
    `back` in the usage log), and does a step feel like one, or does it
    want to skip some (a day stepped through with Alt+[ several times)?
  - The rest of the map (slice 5, same day): is settings walked with the
    keys (`setting` in the usage log) or still clicked? Is Ctrl+K reached
    for when a link is wanted, and is `[words]()` with the cursor in the
    parentheses the right half to stop in? Does Shift+T (`when` `removed`)
    get used, and do "set aside" and "renew" read as what `s` and `r` do?
- **Notes beyond the calendar** (built 2026-10-26/27, `docs/files.md`):
  - Is the Files space opened at all, and from where (`space`,
    `space-swipe` and `file` in the usage log)?
  - Does the swipe work on the real trackpad? The tests cannot fake one.
  - Do files get edited, or only read (the case for having made them
    editable)?
  - Does "ask about this note" get used (`note-talk`)?
  - Do followed links (`link`) and PDFs (`pdf`) get used?
  - Has a picture or a table looked wrong in a real note (the vault has
    1,160 pictures and 77 tables)?
- **The horizon** (2026-10-26): does anything you wanted the agent to know
  sit before it? The date moves in Settings.
- **B · Paper and Ctrl+P** (2026-10-27): is private used more now that it
  is visible and one key away (`private-block` in the usage log)? Does the
  darker paper read well in a light theme? It has not been seen in one.
- **Tab takes a lit date** (2026-10-27, the student's): Tab makes the date
  the deadline and keeps you on the line, writing; Enter is still a new
  line that binds as it is left. Space was the first idea, as Todoist was
  remembered, but it would bind "fri" before "17:00" is typed. Is Tab
  used (`cue` `tab` against `bound` in the usage log), and does anything
  get written after it? The number comes a moment later from the store;
  a note left in that moment keeps its date as a plain `📅`, unbound.
- **Three flaky checks:**
  - `test_day.py` "…only what is new in the other conversations" fails
    between midnight and 09:05: a fixture turn is stamped 09:05 today.
  - The live check "…the block goes with the message" waits 12 s for the
    day's answer, and failed 3 times in about 12 runs.
  - The live check "four kinds arrive as rows" missed the priority
    proposal applied on its own ("told") once in four runs on 2026-11-04;
    the next line then stops the suite (StopIteration on `acts()`).

- ~~Whether **"ask"** is the right word for sending a block.~~ Answered
  2026-10-27: "chat", one word in every state (`docs/keys-proposal.md`).
- Whether **"seen, nothing to say"** wants a mark.
- The type's **weight on a light theme**; the trackpad's **`gain`**.
- Whether the **seal as "made together"** reads as a status rather than
  an identity (fallback ◈; `docs/brand/README.md`).
- **The planner's new actions** (slice 5): whether proposals of each kind
  are accepted — the record in Settings → what the agent may do — and
  whether raising one to "do it and tell me" is ever wanted.
- **The planner prompt's stability:** `e11303c0f1` (2026-10-20: steps take
  a slot beside a big, clear box's do-date) passes all six cases in 3 of 4
  full runs; before it, the planner never proposed steps at all. Still
  wanted: an eval case for a deadline *stated in prose* (the 10-19 case
  turned out to be a box already in the store) and one for "looks done" —
  both wait for notes that have them. Its successor `c61d50c330`
  (2026-10-22, the `project` proposal) passed its four cases in one run.
  The day prompt `de82d8480d` (the same change) failed
  `day-seed-email-date` once (it asked which date was meant instead of
  proposing one), then passed it twice and all six together: watch it.
  Still wanted: an eval case where a project proposal is the right answer.
- **Deadlines #d10 "author response" and #d25 "Proposal of version 1"**
  were ticked done on 2026-10-16, a second apart, two months early: a slip
  or a test? If a slip, reopen them in the store — since 2026-10-20 the
  planner never proposes a deadline the store already has, open or closed.
- **The inbox's class-time match:** anything downloaded during a class
  looks like that course's — watch for wrong filing proposals.
- **A deadline's date history** (2026-10-23, from the student trying to
  reschedule the one overdue task through the agent): until then a moved
  date overwrote the old one, so a deadline moved and then met counted as
  on time. `longhand-check` now keeps each deadline's first date and every
  move (from, to, when) in the ledger, once both the line and the store
  hold the new date; the line keeps one `📅`, as docs/tasks.md requires.
  The dashboard row says "moved twice, first due 20 Oct"; `stats` counts
  on time by the first date, closed after a move, and moves later. History
  starts 2026-10-23: every earlier date counts as its first. What would
  tell: whether the postponements per course say anything the student acts
  on. Not recorded, on purpose for now: who moved it (note, dashboard,
  popup) and why — "the course moved it" and "I put it off" look the
  same; tag a move only if the numbers turn out to need it. Whether the
  agent may propose moving a `📅` (outside its reach, docs/agent.md) is
  still the student's call; with this, such a move would at least be on
  the record.
- **Talking with the planner** (2026-10-23): both real talks until then
  (10-20, 10-23) came back as a plan, `{"proposals": [], …}`, shown as
  "(nothing to add)" — the planner's prompt ends in the plan's format and
  the talk's payload opens with a whole plan. Now the talk's format is
  said again at the payload's end, a plan for an answer is asked for once
  more in the same session, and a second one is said as that; when asked
  for what it cannot do (a `📅`, the box's words, a tick) it says whose
  act it is and the key. Talks are an eval job of their own: the two
  failures are cases (`talk-overdue-due-date`, `talk-test-mark-done`),
  2/2 on `gpt-6.1-sol`. Its instructions live in code (`TALK_MESSAGE`),
  so the prompt version does not change with them — watch the next
  talks. Also since: a do-date or deadline proposed for a day now past is
  moot, and the page will not accept one.
- **The manual's how-to detection** (`manual.asks_how`) is generous on
  purpose: watch for answers that should have used it, or the reverse.
- **A conversation through word edits:** the trade is that a reworded
  question no longer gets a fresh answer — is that right in use?
- **"on" as a cue, and the `#` tag list:** does "on" bind what it should
  not; does the list help or intrude?
- **The notebook's corrections** are enforced by exact words: watch for a
  forgotten line coming back paraphrased.
- **Not yet seen by eye:** the launcher's icon after a real theme change
  (its tile disappears on the theme's own surface); the deadline popup's
  tick, its sound and feel.
- **The improvement loop:** whether replies get rated, and whether the
  weekly review earns its place.
- **Talking about a proposal** (built 2026-10-20, `docs/agent.md`): Enter
  on a proposal, a question or a thing done opens the margin beside the
  dashboard (Ctrl+Shift+Enter on any task, Alt+→ until 2026-10-23: the agent summoned to think it through); the planner answers
  on its own payload, may revise, and an agreement settles it. Watch: does
  the planner settle only when you both agree (it reads your words — the
  one place it decides an outcome)? Is one conversation per task (the margin's
  and the planner's merged, shared by the boxes under it) enough context, or
  too much — and does a long one want trimming? The conversation
  instructions are in code (`TALK_MESSAGE`), not in a prompt file, so they
  have no eval cases yet: add `talk` cases once there are payloads.
- **The day's conversation (slice 1, 2026-10-21):** is it opened (the
  `day` and `seal` counts in the usage log), and for what? Is the pane's
  width enough beside the note, and is the morning line welcome or noise?
  Does a whole day in one session stay fast, and are its answers grounded?
- **The day's eval cases are seeds** (2026-10-21): six, from a throwaway
  vault with made-up notes — a do-date grounded in the note, a date past
  its due refused, a brief, a search, a "how do I" read from the manual,
  "the one thing" without proposals. All pass. Replace them with real
  conversations: rate an answer "not helpful" in the pane (Alt+-), and the
  weekly review names the `eval add` command for it. Are the cards proposed
  only when the conversation calls for them, and do the briefs read right?
- **The day's search:** is it used, and does it find what you meant (its
  queries are in the turn: `searched`)? Is keyword search enough, or do
  you miss notes that say the thing in other words? Are the defaults —
  Daily, Studies, projects, Reference, Career, Archive on — right? The
  first real question (2026-10-21, a throwaway vault) took four searches
  and one whole note, and cited both lines it used.
- **The talk feature's live check "the question settled, its row gone"**
  failed once (2026-10-21) and passed the next run: watch it.
- **The calendar's live checks "…is fetched at once"** failed together
  once (2026-10-21, the calendar saying it had none yet) and passed the
  next run: watch them.
- **Making a project** (2026-10-22): whether the `#` row ("+ make #x a
  project", only for a tag written nowhere yet) is noise while typing new
  tags, or the right nudge — and whether the sidebar's name-derived tag
  (`master-thesis`) is ever kept, or always replaced by a typed `#tag`.
- **The agent's project proposals** (2026-10-22): whether it proposes
  them at all, and whether the ones it does are accepted (Settings → what
  the agent may do, "propose a new project").
- **Ctrl+A as a ladder and Esc letting go** (2026-10-23, from Notion's
  and Craft's select-all): line, then block, then the note; Esc drops a
  selection before it closes the overlay. Watch whether the extra Esc to
  leave after selecting is felt as a cost.
- **Three panes, the bracket keys, the pointer following** (2026-10-23,
  docs/navigation.md; the bracket layout is the student's): `Ctrl+[ \ ]`
  are the sidebar, the middle and the agent's pane (*since 2026-10-28, item
  10: the panes are `Ctrl+1/2/3`, `Ctrl+\` and `Ctrl+|` open and close the
  side panes, and `Ctrl+[ ]` are Back and On*), Alt+←/→ only move, Esc
  backs out one level and gives the keys back where they were, an accent
  frame is around the pane with the keys, and the pointer follows the
  selection. Watch: whether the days on `Alt+[ ]` are found (they were
  `Ctrl+[ ]`), whether anyone misses Alt+→ opening the margin (yes: back
  on 2026-10-25, in the note at the right edge), and whether
  "every selection" for the pointer is felt as help or as the mouse being
  taken (the `pointer` counts in the usage log; *since 2026-11-20, item 25,
  it follows pane changes only, unless Settings says otherwise*).
- **Hints follow the hand** (built 2026-10-30, `docs/hints.md`): any key
  but a modifier alone puts the hover hints away until the hand moves the
  pointer. Watch: whether a hint is missed after typing (moving the mouse
  a hair should bring it), and whether holding Ctrl to read a Ctrl-click
  hint works as expected. The same day, every hover mark (fill, accent,
  box edge) followed the hand too, and hints went warm: 500 ms for the
  first, then at once for 300 ms. Watch whether a lit row is missed after
  the keys, and whether the strip feels quick or jumpy. Then C: after a
  click, the status line names the key once a day per action. Watch
  whether a named key comes into use (`taught` then that action's key in
  the usage log), and whether being told feels like help or a nag.
  Then the look (keycaps) and Hold Ctrl: watch whether Ctrl is held to look
  (nothing in the usage log yet; add `ctrl` if it is wanted), whether the
  badges flash during ordinary Ctrl+key use (they should not: 700 ms), and
  whether the header's badges, two rows under the words, read clearly.
- **A live check that failed once** (2026-10-18, then passed four runs):
  the "when?" box pushing the next line down (11j in `tests/page/run.py`).
  Others, 2026-10-30, each passing on the next run, at a load average near
  4: "a line written a moment before is on it" (the 2026-10-25 save race);
  the planner's do-date written on agreeing, and an auto priority set on
  its own; "@thes…is" offering +thesis; the margin taking its room beside
  the dashboard; and on HEAD itself, "also when written by rename". Under
  load the live suite is flaky in its waits; a failure is real when it
  repeats in the same place.
- **Acronyms, hovered** (built 2026-11-16, item 18's first half): is a
  tip read while reading, or is `a`'s list the way in? Watch for a wrong
  long form (Schwartz–Hearst takes the shortest that fits: "EDA =
  electrodermal" where the paper wrote just that), for a paper's acronyms
  missed, and whether asking the chat about one never spelled out is used.
- **A question's answer, hovered** (built 2026-11-16): are answers read on
  the page, and does the first sentence stand alone now that the chat is
  asked for one? If tips cut answers badly, the agent could give a gist of
  its own (a field in its reply) rather than its first sentence.

### Decided against

- **Multi-language** cue words and prompts — refuted 2026-10-15 by the
  counts it waited for (61 English blocks to 3 Portuguese). Revisit only if
  the ratio moves.
- **Focus mode, and the pomodoro in this tool** — refuted 2026-10-15: no
  sessions in a month. `pomo` stays as the deadline CLI; GitHub issues #1–#8
  (the pomodoro era) were closed with this, pointing here.
- **Pi as the agent's harness** (2026-10-14) — everything it adds over
  opencode lives in the layer this agent switches off.
- **Classes in the page's calendar** (2026-10-17, the student's call) — the
  sidebar's next session and the agent only, for now.

### The record

Everything below is done, settled or superseded, kept as it was written on
the day; the reasoning is in the diary's decisions log.

**Moved from *Open, in order* on 2026-12-09**, built, each as it was
written (numbered as before: code and notes cite them):

0. **The day conversation** (grilled 2026-10-20/21; `docs/agent.md`, "The
   day conversation"): an agent to talk to about the day — the tasks, the
   context, what was written, searchable — in the right pane from anywhere
   (Ctrl+J; Ctrl+Shift+Enter with the block referenced; the seal, moved to
   the header's centre), one conversation a day with a brief carried to the
   next, cross-visible with the block and task conversations, searching
   every folder switched on in Settings and never what is private,
   proposing as the planner does. Slices: (1) the conversation in the pane
   — *built 2026-10-21*: `longhand-agent day`, its own agent
   (`longhand-day.md`), one session a day in the day's state; `DayPane.qml`;
   Ctrl+J, Ctrl+Shift+Enter, the seal at the centre, the date opening the
   sidebar; the morning line; past days read-only; a private day talks
   blind; cross-visibility both ways; `tests/test_day.py` and live checks;
   (2) search — *built 2026-10-21*: `agent/search.py` (folders on or off,
   the daily notes' own always on by default; never private notes or
   blocks, `_Secrets`, other types, identity/money/health/contract/secret
   names, nor what gitleaks flags; IBANs and card numbers masked; withheld
   counted, never named), the agent's `search` and `read` of a file in two
   rounds, Settings → what the agent may search (Ctrl+F), citations as
   links that open a note at its line; `tests/test_search.py`;
   (3) `@` references and proposal cards — *built 2026-10-21*: `@` in the
   day's box lists the note's blocks, narrowing as you type, and points at
   one; the day proposes through the planner's checks into the one ledger
   (`from: day`), each proposal a ◇ card under the answer — kind in small
   caps, the box, the day as a pill, the reason faint — with ↑ onto the
   cards, Enter/Space to do, Del to decline or undo; `tests/test_day.py`
   and live checks; (4) the day's brief — *built 2026-10-21*: the day's
   first run writes each missing brief of the last seven days into
   `days/<date>.md` (once a day, never for a private day, the student's
   corrections applied); every payload carries the last three; Settings →
   what the agent knows lists them, correctable line by line;
   `tests/test_day.py`; (5) its eval cases — *built 2026-10-21*: the eval
   runner knows the day job (said or silent, asking to search or read,
   proposals kept or refused by plan.py's checks, a brief's lines); `eval
   add` joins a later message to its day's first message and the turns
   between; answers are rated helpful or not in the pane (Alt+= / Alt+-, or
   a click), and the weekly review lists the misses with the command that
   makes each a case; six seed cases pass, and the install gate now checks
   `longhand-day.md`; `tests/test_day_evals.py`.
1. **The agent that does things, while the person drives** — designed
   2026-10-17 in a grilling; the whole design is `docs/agent.md`. Checkboxes
   are its environment (structured work, not authored words); who made each
   line is kept in the layer and drawn (the box, ◇, the seal for
   "together"); autonomy per kind of action, all starting at "ask me"; it
   asks when it would have to guess, at most two questions a run; proposals
   and questions are dashboard rows with the app's own keys; a ledger of
   outcomes; its notebook visible and correctable; course documents from
   the Downloads inbox, read in three tiers; a pluggable route to the model.
   In slices: **(1)** who made it (built 2026-10-17) → **(2)** proposals and planning (built 2026-10-17), starting
   with do-dates → **(3)** the notebook, visible (built 2026-10-18) → **(4)** documents (built 2026-10-18: inbox, filing, sidebar, index, reading whole and search) →
   **(5)** the other actions (built 2026-10-18). **Needs from the student:** a new OpenCode
   Go API key (the one in use expired — found 2026-10-17 on the first real
   plan; every agent run fails until it is replaced), and a re-login to
   ChatGPT in opencode before a second model route. (*Both done: the
   OpenAI login renewed 2026-10-17, the OpenCode Go key 2026-10-18;
   `docs/agent.md`, "In use since 2026-10-17".*)
   **The improvement loop, built 2026-10-18** (docs/agent.md): the prompt
   version and model on every run, *helpful / not helpful* on replies, an
   eval set of real runs (cases in the vault), the check before a prompt is
   installed, and a weekly review written when the page opens.

<!-- -->

6. **A sent block keeps its conversation through word edits.** A tick, a
   date or a priority keep it since `7740b51`; changing the words still
   detaches it. Identity in the layer (its last words and place, followed
   through every edit in the page), never a tag in the prose. *Done
   2026-10-18*: `plugin-page/Threads.js` pins an answered block's
   conversation to its first line and carries it through every edit with
   authorship's machinery (`Authorship.carryBy`, now for any line), kept by
   the lines' words in `threads.json`; the runner reads it, so a chat tells
   the model what the block reads now and the open pass does not take the
   reworded block for a new one. An edit made in Obsidian still lets it go,
   as it does a line's authorship. `tests/tst_threads.qml`,
   `tests/test_threads.py`, and the live check that used to assert the
   opposite.
7. **The deadline popup's tick** — the same sound and feel as the page's
   (its own plugin, `plugin-deadline`); its day is already written by the
   check. *Done 2026-10-18*: the page's sound (the same file, written by
   `tools/make_tick.py` for both; off when the page's Settings turned it
   off, never under Do Not Disturb, never on reopening), and the row's mark
   pops, the strike is drawn left to right, the row glows. The popup's bar
   colours had the Qt 6.12 `Color` problem too, fixed. `tests/test_popup.py`.
8. **The logo follows the theme on the launcher** (the page's seal already
   does), and the live launcher looked at once. `docs/brand/README.md`
   tracks both. *Built 2026-10-18* (`tools/theme_icon.py`, a `theme-set`
   hook); the live launcher after a real theme change is still to be seen.
Small, when passing by:

- ~~**Making a project**~~ *built 2026-10-22* (a short grilling that day:
  where it starts, what it asks, what the agent may change, the agent's
  part). A project was a file in the agent's `knowledge/projects/` that
  only the agent or a hand-written file could make. Now the person makes
  one, the runner writes it (`longhand-agent project --tag T --name N`,
  `agent/projects.py`): from the note, `@name` or a new `#tag` when nothing
  matches offers "+ make #x a project" (`@`: Enter; `#`: ↓ then Enter, so
  Enter stays a new line), then asks "name?" under the line; from the
  sidebar, "+ new project" takes "Name #tag" (the name's words when no
  tag). Never over one that exists. The agent may add to a project's file
  but never rename or re-tag it (its H1 and `Tag:` put back by the runner),
  and never makes one: a new `project` proposal, a question only, accepted
  like any card. `tests/test_projects.py`, `tests/tst_tags.qml`, 11d' and
  12i in `tests/page/run.py`.

10. **The keys after the benchmark apps** (grilled 2026-10-27, the design
    and the build plan are in `docs/keys-proposal.md`): panes by number,
    one word "chat" on `Ctrl+Enter` / `C`, back and forward through one
    history, Todoist's keys on the dashboard. Five slices, in order: chat on
    a task, what a row's chat shows, panes by number, one history, the rest
    of the map. Started from the dashboard, where a task had no visible way
    to talk with the agent. *All five built 2026-10-28* (`docs/keys-proposal.md`);
    left from it: "find anything" on `Ctrl+O`, which item 19 may take up.
    (*Taken up: the switcher, projects on 2026-11-17, notes, papers and
    views on 2026-11-20.*)
11. **Hover hints, after the benchmark apps** (study 2026-10-30,
    `docs/hints.md`): A (hints follow the hand), D (hover marks too),
    B (warm hints) and C (the key named after a click) are built; then the
    look, from six mockups: keycaps for the mouse (with E, a hint that
    fits) and Hold Ctrl for the keyboard (F), both built the same day.
    Left: hints that graduate (G), which wait on use. (*Built 2026-11-30
    for the lines under the chat boxes, `docs/hints.md` G.*)

<!-- -->

16. ~~**Dates with no cue word**~~ *decided and built 2026-11-15*: a date
    alone at a box's end is its **📅 deadline** (the student: "if there is
    nothing, assume it is the deadline — you cannot plan a do-date without
    a deadline first"). "- [ ] essay monday" binds as "by monday" does,
    lit up as typed, Backspace keeps it words. Bare words that count: a
    weekday (sat/sun/wed only after this/next), today, tomorrow, next
    week/month, a day and a month by name, an ISO day, a dotted day; each
    maybe with a time (colon or am/pm). Never a month or a number alone,
    never after from/since/after/of/about/last/every/on…, never after a
    Tasks mark. Dotted days are day first ("12.11", "1.5.", "12.11.2026")
    and read everywhere a date is read (the cue, "on 12.11", `Ctrl+D`'s
    "when?", the dashboard's `t`, `pomo`); in a cue with no cue word both
    numbers need two figures or a trailing dot, so "exercise 2.3" and
    "python 3.12" stay words (`Bound.js`, `Dates.js`, `cli/pomo`).

<!-- -->

20. ~~**A question's answer, one click away**~~ *built 2026-11-16* with
    item 18's "a question's answer, hovered" (`0af67ba`, `5e2062a`;
    `docs/files.md`, "A question's answer, hovered"). The answer shows
    over the mark on hover, under "you asked: …"; `Enter`, or a click on the
    mark, opens the paper's chat at that exchange, lit and held there; the
    paper's marks list shows each answer's first words; a question's row in
    the project's view opens the paper on that mark. Each answer is tied to
    its question in the chat (`Answers.js`, its own `hN:` part when asked
    together), and "N more answers after it" when the talk went on. What
    was asked (2026-11-16, the student: "accessing

    the answer to a question by clicking on it, or a similar experience, not
    sure"). Follows item 15's reader. Today an answered question is only
    marked as answered — on the page, in the paper's marks, in the
    project's Open list — and its answer stays in the paper's chat, so
    finding it again means opening the chat and scrolling. The idea: a click
    on the question (or `Enter` on its row) brings its answer up. Undecided,
    so the "similar experience" is open:
    - **Where it shows:** the chat scrolled to that answer and lit a
      moment, as a quoted passage lights on the PDF; or the answer folded
      open under the question's row; or a card over the mark on the page.
    - **Which places:** the question on the PDF page, its row in the
      paper's marks, its row in the project's view — maybe all three,
      maybe the marks first.
    - **Needs:** each answer tied to the question it answers in the paper's
      chat (asked alone, attached, or one of several asked together with
      `Ctrl+Enter`, item 15's (d)), so the click finds the right turn; a
      question asked again keeps its answers in order, the newest shown.
      The answer is still never written into the person's reading note.
21. ~~**Recheck GPT-6.2 Sol, around 2026-11-20**~~ *rechecked and routed
    2026-11-18*: the ChatGPT sign-in reaches `gpt-6.2-sol` from Codex 0.170.0
    on, and opencode does once the model is under `provider.openai.models`
    (both added; `~/.codex/config.toml`'s default is now 6.2 Sol, high).
    The student chose the Codex route for Longhand, thinking high: built
    the same day (`codex/<model>`, docs/agent.md, "The Codex route"), and
    `model`/`planModel` are `codex/gpt-6.2-sol`, both variants `high`.
    Signed in the same night; on the 25 cases with Fable 5.2 as the new
    judge, 6.2 Sol 25/25, Opus 5.5 24/25, 6.1 Sol 20/25 (docs/agent.md).
    What was parked (2026-11-17, the student:
    "I'll recheck in a few days"). OpenAI released `gpt-6.2-sol` on
    2026-11-17, but a ChatGPT login can't reach it yet. Through opencode,
    and through the Codex CLI itself (0.169.0, which has no details for the
    model yet), the answer is "not supported when using Codex with a
    ChatGPT account". The runs stay on `gpt-6.1-sol`. Also, opencode 2.3's
    built-in model list stops at 6.1. **The check:** `codex exec -m
    gpt-6.2-sol "Reply with just: ok"` answers. **Then:** add the model
    under `provider.openai.models` in opencode's own config, switch
    `model` and `planModel` in Longhand's config, and run `longhand-agent
    eval run --model openai/gpt-6.2-sol` before trusting it. An API key
    would reach it today but is billed per token, so it isn't the plan.

<!-- -->

29. **Zotero, what is left** (2026-12-06, the student: "write about this
    … so we remember to tackle that later"; `docs/zotero.md`, "Next"):
    in-text citations ("Gero (1996) shows…", Pandoc's bare `@key`, drawn
    as the name in the sentence) and citation keys for PDFs in the vault
    that Zotero does not have. Also there: one key for all of To get,
    tidying hints, the agent and Zotero's PDFs, writing back. (*All built
    by 2026-12-09: `docs/zotero.md`, "Next", each struck there.*)

- ~~**Tag suggestions while typing**~~ *done 2026-10-18*: `#` and a letter
  offer the tags that exist — the projects', then those written in the
  notes, most used first (`Tags.js`) — in the `@` list; never for a lone
  `#` (a heading on its way), never once the word is a tag already.
- ~~**"on" as a cue word**~~ *done 2026-10-18*: "conference on the 8th of
  Feb" binds — but only when a weekday or a month follows "on", so "work on
  part 3" and "focus on today" stay words (`Bound.js`, `tests/tst_bound.qml`).
- ~~**The calendar and the open pass race**~~ *fixed 2026-10-18*: the open
  pass and the day's plan wait for the fetch the opening started (at most
  20 s); the live suite checks the order with a slow fetch.


Everything waiting, in one place. The freeze decided the order on
2026-10-15 with the stats above; new ideas still land here first (date,
where they came from, what they need) rather than in code.

**From the consistency grilling, 2026-10-17** (`docs/tasks.md`):

- **A project as one continuous page.** Every section of a project in one
  scroll, newest first, editable in place, each edit landing in its day's
  note — the Tana feel on markdown. Needs writing another day's note while
  it is on screen and finding blocks by identity, which the consistency work
  builds; after it.
- **A sent block keeps its conversation through edits.** Conversations are
  keyed by a hash of the block's words, so editing one word after asking
  detaches the reply. Identity in the layer (its last words and place,
  followed through every edit in the page), never a tag in the prose.

**From the week of classes, 2026-10-15** (the student's own three, on
lifting the freeze; the numbers above cannot see any of them):

- **Checkboxes have no depth.** As soon as a checkbox exists it tends to
  become a task with a deadline, so it has to be one of two things: a
  subtask of something that gives it its meaning, or self-contained enough
  to still mean something in a few days. Otherwise it is random text that
  will not be understood later — which is the 2/22 in different words.
  **Shaped 2026-10-15**, after an evening on it: three kinds of box told
  apart by one rule, lifespans for each, and a dashboard to meet them in.
  The design is item 2 of the order below; the reasoning is in the diary's
  decisions log. Nothing built yet.
- **The agent knows nothing, so it feels useless.** Asked a question, it
  has no access to anything and answers from nothing. It needs to get
  smarter and smarter. *First step done 2026-10-15:* a block sent from
  under a `# Course #tag` heading carries that project's sections of the
  earlier daily notes (recent ones in full, older named only) — that
  project only, private parts and `agent: false` days out, the open pass
  untouched. Still open, in the order they are worth: the timetable (item
  2) so it knows when the next session is; what the CLIs can do, for "how
  do I add a deadline?"; tier 1 observability. This is the live end of "the agent's tools" below,
  and the stats' 31 declines are its symptom: the student stopped offering
  because there was nothing to gain. Note the allowlist is the *design* —
  the payload is deliberately narrow and logged before inference — so
  "smarter" has to mean a wider allowlist and better local context
  (curriculum, projects, the timetable, its own history), not a shell and
  not a `read` tool. Tier 1 and 2 of that item are the cheap half.
- **The agent needs a way in that is not a keyboard shortcut** (2026-10-15,
  the student's answer when asked whether the send prompt should go): "this
  is a core feature that should not be only under a specific trigger."
  **Done the same day:** the header holds **ask** — outside the canvas,
  beside the date, the pin and the agent mark, so no mark goes back on the
  student's words (the gutter was the alternative and lost on exactly that
  ground). It sends the block the cursor is in, dim when that block carries
  a sign, faint when it does not, and says why when asked anyway. With it
  there, the send prompt went: nothing interrupts writing to offer the
  agent any more. **The second half, 2026-10-15 evening:** a pass in flight
  is now visible where the work is — the block's gutter mark carries a
  light travelling down it from the moment the student asks until the
  answer is back, and the header's **agent** brightens for the same span.
  Marked at the *ask*, not at the launch: a send waits for dates to bind
  and for the note to be written, and "did that go?" is precisely what the
  mark answers. A mark that moves is still thinking; a mark that rests is
  answered; the two are never the same shape. Left: whether the word "ask"
  is the right word once it has been lived with.
- **The agent had not been working at all** (found 2026-10-15, while
  answering "is the connection with opencode actually up?"). It was not:
  opencode 2.0.29 dropped `--pure`, `--dir` and `--variant`, printed its
  usage to *stdout* and exited **0**, so every pass of the day died and the
  page looked exactly as it does when the agent has nothing to say. Three
  fixes, in the order they matter: the invocation (`--standalone`, the
  working directory passed as the process's own, the variant riding on the
  model as `provider/model#variant`); a run that produces no text, no
  session and no error is now *recorded* as a failure and the page says so
  in a line under the cursor; and the invocation is a tested contract, not
  an implementation detail — `tests/test_agent.py` asserts the flags, the
  empty working directory, and that no flag opencode no longer knows is
  passed. The ledger also had to change: opencode stopped reporting cost in
  the event stream, so each pass reads its price back from its session
  (`opencode session export`), best effort — a pass that happened is never
  failed for want of its price. Verified live: a real `chat` pass came back
  with a reply, $0.0021, 7357 tokens.
- **Staging is not a useful state, and its mark is confused with the
  running one.** Once the student has decided *not* to send a block, being
  shown that it still "could be sent" is noise; `Ctrl+Enter` already sends
  a block on demand, so staging adds nothing a key does not. The hollow
  staged mark also reads as the loading indicator, which is a nice thing in
  itself. **Done 2026-10-15** (a fix): staging is gone — no `staged` state,
  no hollow gutter mark, nothing held between the prompt and the send. A
  block is sent from where the cursor is with `Ctrl+Enter` whenever the
  student wants it, asked about or not, and the only mark on the student's
  words is a reply (accent until read, dim after). A ticked box is now a
  sign of its own (`triggerFor`), so the tick trigger survives staging's
  removal. Left: whether the send prompt itself should stay, given it was
  answered yes once against no 41 times — the student's call, not the
  numbers'.

**To discuss, evening of 2026-10-12** (from a day of real use; each one is
a fix or a feature to decide first):

- **The veil hurts reading.** Done 2026-10-12 (a fix): the veil is gone;
  the student's words are always at full strength, and the gutter marks
  that were already there carry the agent's state (hollow staged, filled
  reply, accent until read). Left for after the freeze: whether "seen,
  nothing to say" needs any mark at all (a hairline while the cursor is in
  the block?).
- **The measure.** Done 2026-10-13 (a fix): a line holds at most 72
  characters of the page's own type, in the window and on the overlay
  alike (`measureChars`, counted with the font's average character width),
  so zoom keeps it: zoomed in, the column widens with the letters; zoomed
  out, the space beside it grows; a window narrower than the measure wraps.
  In the window the column is centred beside the sidebar, and an open
  margin moves it left only as far as it must. Left: a proportional face
  for prose (the page draws in the system monospace).
- **Vertical rhythm.** Done 2026-10-12 (a freeze exception the student
  asked for): the space above each row comes from what it is and what came
  before (Rows.js `SPACE`, in body ems) — headings 1.75 / 1.4 / 1.1 / 0.9
  above and 0.35 below, list items 0.25, lines of text 0.25, a change of
  kind 0.5, the lines of one quote / fence / frontmatter 0. Blank lines are
  one paragraph's space (0.75) however many, and count towards a heading's.
  2026-11-13: the first blank line is a paragraph's space, each one after
  it a whole empty line (Enter pressed again moved nothing, the empty lines
  piling up unseen). 2026-12-05: every blank line is one whole empty line,
  on top of the rhythm and taking nothing off a heading's space.
  Left: lines that wrap inside one row keep the font's own line height
  (~1.3) — Qt's TextEdit has no line-height setting.
- **Numbered lists don't nest.** Fixed 2026-10-12: Tab / Shift+Tab move an
  item into the kind of its new level (after "1." a bullet moved out is
  "2."; under bullets a number moved in is a bullet), a first child that is
  numbered starts at 1, and the list's numbers count on within each level
  (Rows.relist). A marker typed into an empty item replaces it ("2. " then
  "- " is a bullet). 2026-10-27: so does one typed at the start of an
  item's words (a bound checkbox excepted), and Enter inside a numbered
  list numbers on the items below (it only numbered the new line).
- **Trackpad scrolling felt slow.** Fixed 2026-10-13: Qt's Flickable moves
  1:1 with the fingers and stops dead on lift, where the rest of the
  desktop scrolls further and glides (and Omarchy scales all touchpad
  scrolling by 0.4). TouchScroll.qml takes the two-finger scroll on the
  note, the margin and what's next: `gain` 2.0 while moving (1.6 at first; "a bit faster"), the
  Flickable's own glide after a quick lift; a mouse wheel is untouched.
  Tune `gain` (and the glide's deceleration) from use.
- **The "deadline?" prompt lost to list writing, and to the agent.** Fixed
  2026-10-13 (the student counted two broken parts at odds as one fix):
  the prompt is gone. Dates.js reads a checkbox's date in the page as it is
  typed — the same phrases `pomo deadline when` reads, the same way
  (tst_dates.qml), handing the store an exact `YYYY-MM-DD HH:MM` — so the
  date lights up with its pill pending, and leaving the line binds it, as
  Todoist does. Backspace right as it lights up, Ctrl+D, or Ctrl+Z after
  the binding keep it words (the last removes the deadline it made). Only a
  line typed in is recognised: an old note's "by friday" stays words until
  Ctrl+D. A list is staged for the agent only when the deadline queue is
  idle, so the agent sees its dates as deadlines and proposes none — the
  root of the 2026-10-12 tangles and duplicates. Found on the way: the page
  read the cursor's line a moment before the editor's text caught up, so a
  keystroke at a line's end looked like leaving the line (the prompt storms
  in usage.tsv); the line is now read once the edit is whole. Still open:
  "on" as a cue word ("conference on the 8th of Feb").

**Proposed order** (unless the numbers say otherwise):

1. ~~**Projects for notes** (14.6i)~~ — **done 2026-10-15**, the first thing
   off the lot; see the step above. Left for later: the sections as one
   readable run instead of a list to jump from, and a project's deadlines
   beside its notes. Class notes findable by course without
   knowing the date. Convention in use since 2026-10-12: one `# Course #tag`
   H1 per class, notes under it with H2/H3…, course deadlines carry the same
   tag. Rule: a tagged heading claims everything under it until the next
   heading of the same or a higher level — an H2 never ends an H1. First
   version: from the sidebar's projects, every section of that tag across
   days, newest first, opened in place.
2. **Tasks that live, and a dashboard to work them** (designed 2026-10-15;
   Basecamp's Fizzy read for its archival rule). Three layers, in the order
   they are worth:
   - *Depth, with no new syntax.* Markdown already carries both hierarchies
     and the page already edits them: indentation under a box is a subtask
     (`Rows.relist`), and the heading chain is project › section (the tagged
     H1 rule of item 1). The store records neither. Binding should keep the
     **heading path** and the **parent box's id**, so a bare box — no
     project, no parent — becomes detectable, and every view can show a task
     where it came from: "Design Theory › Essay 2 › draft intro" instead of
     "draft intro". That answers "random text I will not understand later"
     by display, rather than by asking the student to write better boxes.
     **Done 2026-10-15:** one grammar for a checkbox line —
     `plugin-page/Task.js` with its Python twin `agent/task.py`,
     cross-checked over 32 lines and 9 notes by `tests/test_task.py`. It
     replaced four regexes in the agent, reads the whole Obsidian Tasks
     vocabulary (📅 due, ⏳ the do-date, 🛫 ➕ ✅ ❌, 🔁 recurrence, the five
     priority glyphs, `[est:: ]`, `^dN`), tells the three kinds apart, and
     carries each box's heading path, project, parent and depth. Two things
     the old regexes got wrong came out with it: a checkbox inside a fence
     or the frontmatter counted as a task, and the payload's intentions
     section read days marked `agent: false`. `stats` now counts
     commitments (a box with a date or a priority) apart from note boxes,
     so the number the tool is judged by survives the new rule.
   - *Lifespans.* One rule tells the kinds apart: **a box becomes a task the
     moment it is given a date or a priority, and stays a note box
     otherwise.** A **note box** is thinking, disposable, and carries 7 days
     of silence; a **task** 30; a **deadline** never decays by silence,
     because it is judged by its date — but one whose date passed with
     nothing done to it for a fortnight is auto-**hidden**, the state the
     store already has. Silence is reset by any touch: edited, ticked,
     rescheduled, named again in a later note, or kept on purpose. Two rules
     keep it humane. The decay is **in the view, never in the file** — an
     old note is history, so the line is not rewritten and stays findable
     through its project, which also makes archival reversible for free. And
     **nothing goes without first appearing as about to go**: a dim
     countdown on the row through the last quarter of its life (Fizzy warns
     at 75% of its 30 days, and turning the knob down touches every card so
     a settings change never evicts anyone). The panel's `recent = age < 7`
     with older days folded is already a crude one-period version of this.
   - *The second encounter.* Three verbs an old box does not have today:
     **when** (give it a do-date), **not now** (postpone by hand), **drop**
     (`- [-]` with a cancelled date). Ticking it is a lie, ignoring it is
     the 2/22, and those are currently the only two options.
     **Done 2026-10-15:** the dashboard, full width, `Ctrl+T` (it replaces
     the margin's narrow what's-next). Rows group by what they ask of you —
     DUE, DOING (a do-date), TO SCHEDULE (a priority and no day) — and then
     by project, each row carrying its heading path, its dates and when it
     was written. The verbs: **Enter** opens the line in the note,
     **Ctrl+Enter** closes it out, **t** asks when in words (read by the
     note's own `Dates.js`, written as `⏳ YYYY-MM-DD`), **p** walks the
     three priorities, **Del** drops (`- [-] … ❌ <day>`), **Ctrl+Z** takes
     a tick or a drop back. Every edit is surgical — `Task.js` keeps the
     words byte for byte and rebuilds only the metadata tail — and lands in
     the day the line was written, whether that is today's note in the
     editor or another day's on disk. Enter in the deadline popup opened
     *nothing* and meant *done*; it now opens the line there too (`d` still
     closes out), so one key means one thing across the page, the popup and
     the dashboard. **Not now** (`s`) and `g` (grade) came with the
     lifespans, 2026-10-17. Tests: `tests/test_task.py` for the line editing,
     `tests/page/run.py` for the dashboard driven live.
     **Drawn 2026-10-15**, after the first version read as a wall of data:
     the dashboard borrows the note's own idiom rather than inventing one.
     A date is a pill as it is in the note (outlined for the day it is
     owed, filled for the day you mean to work on it, urgent when it is
     late); a box is the note's checkbox, clickable; priority is a mark
     beside the box, not a word in the row. Bands carry the course's own
     name with its tag beside it — the curriculum's name, else the heading
     the notes themselves use — in the theme's heading colours, one for the
     three bands that say what a row asks of you and another for the
     courses. The dated sections are banded by month. Under the words, in
     faint, the section it was written in and how long ago, with the course
     dropped when the band above already says it. A row's space comes from
     what it is, as `Rows.js` does for the note, and the column is 1.45
     measures wide and centred, because a list is wider than prose but not
     as wide as the wall.
     **Lifespans built 2026-10-17:** the silence clock lives in the layer
     (`agent/lifespan.py`, `silence.json`), the note is never rewritten,
     and what runs out waits folded under **not now** with whatever `s`
     put there by hand; `r` keeps a box, `g` grades a deadline, and a
     deadline open a fortnight past its date steps aside through
     `longhand-check`. Every row counts down through its last quarter, and
     on the clock's first day nothing past its life went without that
     countdown. Reasoning in the diary's decisions log; tests in
     `tests/test_lifespan.py`, `tests/test_check.py` and the dashboard
     section of `tests/page/run.py`.
   Also settled: **two dates, due and do.** The due date is a fact you
   receive; the do-date is the decision students avoid, which makes it the
   agent's job — workload across the next fortnight by project, proposed
   do-dates on the empty days, and a proposed **effort estimate**, offered
   and accepted rather than asked for, because nobody fills those in. All of
   it is arithmetic over the deadline store and the task list, both already
   in the payload; the timetable (item 3) is what turns "the 24th is free"
   from a guess into a fact.
   The line keeps the Obsidian Tasks vocabulary it already half-speaks (📅
   due; then ⏳ / 🛫 for the do-date, 🔁 recurrence, 🔺⏫🔼🔽⏬ priority, ✅ a
   done date, `- [/]` and `- [-]` as states), so a note still reads in
   Obsidian on the Mac and as plain text anywhere. Richness on disk, quiet
   on screen: the page draws its own rows, so metadata appears as marks and
   pills rather than emoji soup.
   **The dashboard** is full-screen, and the pinned twin of `SUPER+ALT+D`
   the way `SUPER+ALT+\` is of `SUPER+ALT+=`: the popup is the glance, the
   dashboard is where the work gets done. Marking something done there ticks
   the line in the daily note — which means the dashboard has to be a
   **shape of the page**, because the page is the one writer (`longhand-agent
   tasks` is read-only for exactly that reason). The gathering already
   exists: `longhand-agent next` returns every unticked box in every note
   ever, and `buildTaskRows()` already assembles deadlines, boxes by day and
   what the agent raised into one list. What it needs is context on each
   row, grouping by project and by week, the three verbs, the entropy
   countdown, and **one verb alphabet** shared with the popup (Enter go,
   Space tick, `t` when, `p` priority, `s` not now, `g` grade, `x` drop —
   today Enter means done in the popup and go-to in the panel). In the note,
   language; in the dashboard, keys — with rescheduling the one place that
   takes typed words, parsed by the note's own `Dates.js`.
3. **Timetable sync** (2026-10-11) — the project list follows the real
   timetable instead of the copy written on 2026-10-11. Pull, not push:
   when the page or sidebar opens and the last copy is older than an
   interval (an hour?), the runner re-fetches the university's `.ics` feed
   (with "unchanged" checks, so it costs nothing when nothing moved), keeps
   it in the state folder, and matches courses by timetable code
   (`M_IC_IntSem_W26`). The course list moves out of the agent's knowledge
   into a file the model cannot rewrite, so an agent edit can never drop a
   schedule; today's session lines stay as a fallback. **Built
   2026-10-17** (`agent/timetable.py`, `tests/test_timetable.py`): the
   sidebar's next session and the agent's next two weeks follow the feed;
   classes stay out of the page's calendar for now. Set in the page since
   the same evening: **Settings → Calendar** (`Ctrl+,`) takes the address,
   fetches it at once and says which courses it found. First real link
   (2026-10-17): IT:U's `ical-stream.php` token link redirects to its
   sign-in, so it does not work yet — **needs** a link the portal serves
   without a login (a subscribe link, or a renewed token).
4. **Multi-language** — cue words ("bis Freitag", "até sexta", "para el
   viernes") and the page's prompts in DE / PT / ES, at no cost in speed.
   *Refuted 2026-10-15 by the counts it was waiting for* (61 English blocks
   to 3 Portuguese). Stays here; revisit if the ratio moves.
5. **Focus mode** (14.7) — where the pomodoro comes back in (resurface it
   then, per 2026-10-11). *Refuted 2026-10-15*: 0 sessions in a month. The
   question to settle first is whether the pomodoro belongs in this tool at
   all, not how to dress it.
6. **Structure** — split `Page.qml` into tested modules (bound lines,
   runner queue, what's next); install by symlink so the repo is the
   install; one deadline-store parser for both plugins. *Bound lines, the
   runner queue, what's next and one store parser done 2026-10-30* (Open,
   item 4); the symlink install stays out (the plugin folder refuses them).

**Not ordered yet:**

- **How far does private go?** (2026-10-15, from asking what the new toggle
  actually covers.) The toggle is the whole note; a `> [!private]` callout is
  the block. The model and its edges are written up under "Privacy" in
  `docs/diary.md`; the one that needs a decision is the first: a dated
  checkbox in a private note still binds, so its title, project and date are
  in the store, and every payload carries the store whole. Three ways out,
  none obviously right: a private note binds nothing (you lose the deadline
  you meant to keep); it binds but the deadline is marked private too and
  left out of the payload (the store grows a privacy flag, and "what is
  due?" stops being one list); or it stays as it is and the rule is stated
  plainly — your words are private, the commitments you make are not. Also
  waiting: a keystroke and a visible treatment for the block-level callout,
  which is typed by hand today and reads as a callout rather than a
  guarantee.

- ~~**A face for prose** (2026-10-13)~~ — **done 2026-10-15.** The page is
  set in iA Writer Quattro S (from `ttf-ia-writer`, already on the machine),
  chosen against Duo S and the monospace by rendering a real class note in
  each: Quattro stops headings wrapping and carries noticeably more words a
  line. Code and frontmatter keep the monospace. `font` / `codeFont` in the
  config name others; the default is the first face present of Quattro S,
  Duo S, the shell's own. The measure is now counted on a lowercase
  alphabet (72 characters is 2.8 alphabets) rather than Qt's
  `averageCharacterWidth`, which over-counts capitals on a proportional
  face and is identical for a monospace — at zoom 1 the column went from
  661px to 631px for the same 72 characters. Left: nothing, unless the
  weight reads heavy on a light theme after a day's use.
- ~~**Emphasis, drawn** (2026-10-15)~~ — **done the same day.** The fear was
  that styled spans needed a mapping between drawn offsets and the body's,
  the riskiest change in the editor. They do not: a row with emphasis becomes
  rich text whose *plain* text is the body character for character, with the
  markers in a span one pixel tall and transparent. Qt keeps one document
  position per character either way, so the cursor, the selection, the search
  painting and the bound-line rewriting never learn that anything changed —
  `prefix + body == line` holds exactly as before, and a row without emphasis
  is still plain text and takes no new code path at all. The question the
  entry left open answered itself: the markers are hidden only while they are
  doing a job, so breaking a pair (deleting one `*`) brings them back at full
  size, which is how you see them to edit them. No cursor-dependent reflow,
  no jiggle on entering a line. `white-space:pre-wrap` is load-bearing —
  without it the renderer eats runs of spaces and the trailing space of a
  line being written, and every offset after them is off by one; the test
  that proves the drawn text strips back to the body covers it.
  What this also found: the page was heavy because the iA Writer families
  declare the same weight for every style, so Qt handed back the **Bold**
  file for a normal weight — `**bold**` had nowhere heavier to go. Naming
  the cut (`font.styleName: "Regular"`) fixes both, and the contrast
  softening of the morning (a fifth back from the theme's maximum) went
  with it: it was treating a symptom, and with the real Regular in place it
  only cost legibility.
- ~~**Hidden markers are still editable, and Backspace eats them**~~ — **fixed 2026-10-15**
  (`60c5664`, a pair of markers is one thing to the cursor). (bug,
  2026-10-15, the student's, the evening emphasis landed). A marker drawn to
  nothing is still a character: the cursor can stand between the two stars
  of a pair and Backspace takes one. Measured, from the end of each:

  | from | Backspace 1 | 2 |
  | --- | --- | --- |
  | `a **bold**` | `a **bold*` — **markers appear** | `a **bold` |
  | `a *it*` | `a *it` — markers appear | `a *i` |
  | `` a `c` `` | `` a `c `` — markers appear | `` a ` `` |
  | `a ~~gone~~` | `a ~~gone~` — markers appear | `a ~~gone` |
  | `a ***both***` | `a ***both**` — *nothing visibly happens* | `a ***both*` — markers appear |

  So one keystroke changes nothing you can see except make the markdown
  pop into view, and on `***both***` the first one silently demotes bold
  italic to bold with no feedback at all. Walking right with the arrow keys
  costs two dead presses at each boundary (`a **b** c`: 2→3→4 crosses the
  two hidden stars).

  The rule it comes from was a choice made the same evening — markers are
  hidden only while they are doing a job, so breaking a pair brings them
  back "which is how you see them to edit them". Lived with for an hour,
  that is wrong: it makes an invisible character deletable and turns an
  ordinary Backspace into a mode change.

  **Wanted** (the student's own words): never see the `**` again once they
  are in. To take emphasis off, either delete the whole emphasised text or
  select it and press the key again. Which means the pair has to behave as
  one thing — the cursor steps over it rather than into it, Backspace at
  the outer edge takes the pair (or the last letter, never a marker),
  Delete likewise, and a selection's ends snap outside it. That is cursor
  arithmetic on top of the drawn row, not a change to how it is drawn, so
  `Emph.js` and the one-position-per-character guarantee stay as they are.
  Test every marker and the nested combinations (`**`, `*`, `` ` ``, `~~`,
  `***both***`, `**bold *and* italic**`), since they already differ.
- ~~**Asking an answered block again**~~ (bug, 2026-10-15, the student's) —
  **fixed the same day.** `Ctrl+Enter` on a block that already carried an
  answer ran the whole pass again. Two things made that clearly wrong rather
  than merely wasteful: a block's identity is the fnv1a of its *text*
  (`Blocks.js`), so a block that still carries its answer is text that has
  not changed — the second pass sends the identical payload; and `apply()`
  does `rec.update({... "reply": ...})`, so the second answer *overwrites*
  the first. It was not two opinions to compare, it was paying ~7k tokens to
  destroy one. Now the word in the header reads "reply" and the key opens
  the conversation on that block, cursor in the box — which continues the
  opencode session the first pass opened, so only the new message travels.
  No escape hatch for a forced re-run, deliberately: edit the words and it
  is a new block that runs as usual, and if the answer was poor the thing
  you want is the follow-up, not the same question.
- ~~**A sent chat message vanished until the answer came**~~ (2026-10-15) —
  the turns were read from the day's state file, which the runner writes
  only when the pass is done, so the box emptied and nothing appeared for
  the length of a run. The page now holds the turn it just sent and draws it
  at once, with *thinking* under it (breathing, and counting seconds after
  four of them — the difference between a slow pass and a hung one), and
  lets go of the held turn when the runner's own copy arrives.
  That uncovered a real one underneath: **a binding is not refreshed until
  after the handlers of the property it depends on have run**, so anything
  reached from `AgentState.onStateChanged` that read the `blocks` binding —
  the chat settling, `checkAccept`, the unread count — was looking at the
  state *before* the one that had just arrived. It showed as the sent
  message drawn twice, and only sometimes, because any other read of
  `blocks` in between would refresh it. `record()` and `recount()` now read
  `state` directly. Worth remembering next to the `advanceWidth` lesson:
  that one was a dependency that was never captured, this one is a captured
  dependency that is not yet up to date.
- **Tag suggestions while typing** (idea, 2026-10-11) — typing `#` offers the
  tags that exist (the projects list), so a new tag is a choice, not a typo.
  The sidebar list is the first step; this would be the stronger guard.
- **The agent's tools: observability and onboarding** (2026-10-14, from
  asking whether the loop needs a harness of its own) — it already runs
  inside one: `opencode run --pure --format json --agent longhand`, with
  every tool and permission denied in `agent/opencode/longhand.md`. Pi
  (pi.dev, MIT) was weighed as a replacement and rejected — everything it
  adds over opencode (TUI, extensions, skills, session trees) lives in the
  layer this agent switches off, so it would be a new dependency for no new
  behaviour. The question worth keeping is the opposite one: use *more* of
  the harness, so whoever is onboarding can ask what the software does and
  so the loop can be understood under the hood. `docs/diary.md` already
  left the door open ("adding tools later is one line in the agent
  definition"); three tiers, to decide separately:
  1. *Observability* — a second agent definition (`student-dev`) with
     tools, pointed at the repo and `~/.local/state/longhand`, never
     at the daily folder; behind something like `longhand-agent explain
     --date D`, answering "what did it see, what did it say, what did it
     cost, why was it silent" from the payload log, the event stream and
     `cost.tsv`. It reads logs, not notes, so it costs nothing in consent.
     Free of the trade below.
  2. *Self-knowledge* — "what can you do?", "how do I add a deadline?"
     needs a payload section (the CLIs' own `--help`, or a written
     capability list), not a shell. Static, auditable, cheap.
  3. *Internet, and tools for the student agent itself* — the one that
     needs a decision, because it cuts against principle 3. With a `read`
     tool the private-block strip is decorative: `guard_write` guards
     writes only, nothing guards reads, and the acceptance test inspects
     the payload. The payload log also stops being the complete record
     *before* inference — what the model actually read would only appear
     afterwards in `.events.jsonl`, a trace instead of an audit. And
     `websearch` turns a diary line into a query at a third party, which is
     a consent question for a tool meant for other students, not a config
     flag. The shape that survives: the model *asks* for a lookup in its
     structured reply, local code fetches it and puts the result in the
     next pass's payload — the same inversion already used for proposals,
     where local code runs the command and the model never does. Costs a
     round-trip; keeps the audit trail and the student's say.
- ~~**To decide, not build:**~~ — **settled 2026-10-17** by rule 7 of `docs/tasks.md`
  (Enter writes a deadline no line holds into today's note, which makes the
  words the person's). Enter twice on a deadline in what's next writes
  its whole line into today's note — the words are the deadline's title,
  which may have come from an agent proposal. Keep, or offer only to bind an
  existing line? (principle 2, 2026-10-11)
- 14.8 study mode · 14.9 phone capture, external reading.
- From the old parked list: analytics (`history`), daily counter. (Deadline
  entry from the popup was absorbed by 14.4; `.ics` import became the
  timetable sync above.)

## v0.1 Keyboard contract
```bash
pomo toggle  # start/pause/resume
pomo skip    # next phase
pomo status  # JSON for scripts/bar
```

Hypr bindings (the page's keys sheet can take these over into
`~/.config/hypr/longhand.lua` instead, since 2026-10-16; see the README,
"Every key, and moving one"). As they are now (`plugin-page/hyprkeys.py`):
the deadlines left D for U on 2026-11-25, and the page runs in a process of
its own, `longhand-window`, since 2026-12-04:
```lua
o.bind("SUPER + ALT + P", "Pomo toggle", "pomo toggle")
o.bind("SUPER + ALT + N", "Pomo skip", "pomo skip")
o.bind("SUPER + ALT + O", "Pomo popup", "omarchy-shell longhand.pomo toggle")
o.bind("SUPER + ALT + U", "Deadlines popup", "omarchy-shell longhand.deadline toggle")
o.bind("SUPER + ALT + equal", "Page (today's note)", "longhand-window toggle '{}'")
o.bind("SUPER + ALT + backslash", "Page alongside", "longhand-window summon '{\"shape\":\"alongside\"}'")
```

## Decisions
Longer-form design thinking lives in `docs/student-os.md` (agentic-first, cadence, progress, research).

- 2026-09-05: Hybrid, name omarchy-student, v0.1 = keyboard shortcuts
- 2026-10-16: Renamed **Longhand**. The old name said the platform and the
  audience, not the product; the product is the inversion of "agents drive,
  humans steer": the person writes and owns their threads, the agent lends
  help when called and writes only in the margin. Plugin ids `longhand.*`,
  `~/.config/longhand`, `~/.local/state/longhand`, `longhand-agent`,
  `hypr/longhand.lua`, vault `agents/longhand/`; `tools/migrate-to-longhand`
  moves an old install once and leaves the old paths as symlinks. The GitHub
  repo and the local folder keep the old name for now.
- 2026-09-07: Deadlines are manual-first and stay that way. Import was weighed
  and rejected for now: over years of study the feeds were "nothing but chaotic",
  and the deadlines that drive a study week (read ch.7, draft by Sunday, meet
  supervisor) never live in an LMS anyway. So entry has to be forgiving, and the
  store is deliberately shaped for a later read-only ICS sync — imported items
  would land in a separate file, keyed by UID, never written back, so "sync" is
  refetch-and-replace with no merge logic.
- 2026-09-09: Deadline ids are stable references, not row numbers. Sessions
  will attach to a deadline id (student-os.md D7), so a recycled id would make
  old log lines silently point at a different deadline, and rm+add to fix a
  wrong time would orphan a deadline's own history — hence `set`. Plain
  integers are enough because there is one writer: sync is parked and ICS
  import is read-only into a separate file keyed by UID, so the two namespaces
  stay distinguishable on sight (integer = manual, UID = imported). Revisit
  only if a second writer ever appears.
- 2026-09-05: Calendar parked — direct Google/Outlook sync needs two OAuth flows, too heavy. When revisited, start with local `.ics` export (importable anywhere), not live sync. Next: daily counter.
- 2026-09-15: GitHub for phone capture goes in as an *inbox*, not the truth.
  Reasons: no daemon, no API, no auth on this machine (student-os.md principle
  1); Tailscale on a phone is not free (~9%/day typical, known spikes); and
  GitHub can't push to a sleeping laptop, so the laptop pulls on a timer.
  Priority vocabulary is must/should/could — consequence, not date. Full
  reasoning in the git history of `docs/todo-capture.md` (deleted 2026-09-17;
  phone capture is now phase 14.9 and GitHub is no longer assumed at all).
- 2026-09-16: The plan pivots. Daily note, not a todo app: the agent reads and
  answers, consent is per block, enforced by local code that logs every payload
  before inference. The agent may see drafts and essays but produces nothing
  submittable. The loop runs on the laptop only.
- 2026-09-17: Full design review, all branches settled; `docs/diary.md` is the
  reference. Headlines: own editor in the shell (blank page, Omarchy theme), and
  it comes *before* the loop; the agent never writes the note — the page is the
  only writer and also the only trigger (checkbox, `@`, `?`, tick, page open —
  never a schedule); the model has no tools and returns one structured message
  that local code applies; context is an allowlist, so `human/` is simply not
  on it; store wins over note; project = subject, milestones = deadlines;
  unticked boxes go to a panel, never to a question; suggestions carry evidence
  and dismissals are remembered; no cost caps until usage is known. Syncthing,
  the Mac, and the phone are out of the design for now.
- 2026-10-16: The keys sheet may write into the student's Hyprland config, but
  only into a file it owns. Four ways were weighed: a snippet to paste (the
  sheet writes nothing), a file of its own (`hypr/longhand.lua`) loaded by one
  line added to `bindings.lua`, a managed block inside `bindings.lua`, or a
  file in Omarchy's toggles folder. The own file won. `bindings.lua` is
  touched once, with consent given in the sheet and a backup taken first, and
  never rewritten after that. `omarchy refresh hyprland` leaves the file
  alone, and it is plain to see in `~/.config/hypr/`. A key must hold Super;
  a key taken from another bind is unbound with a note and given back when
  the action moves off it. While the sheet waits for a key, Hyprland sits in a
  submap with nothing bound, which it leaves by itself after 30 s.
