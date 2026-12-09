# Working with Zotero

Zotero keeps the person's library: every paper, who wrote it and when, the
collections it is filed in, and the PDFs. Longhand is for reading and
writing with that library at hand. It works with Zotero the way it works
with Obsidian: each keeps its own files, and Longhand reads Zotero where it
is rather than importing a copy (decided 2026-12-05; the benchmark and the
plan are in the "Longhand vs Zotero" doc).

## Slice 1: read-only (2026-12-06)

- **Where from.** Zotero's local API, `http://localhost:23119/api/` (Zotero 7
  and later; on in Zotero under Settings → Advanced → "Allow other
  applications on this computer to communicate with Zotero"). No account,
  no key, nothing leaves the computer. `agent/zotero.py` reads the
  collections, the top-level items and their PDF attachments, and keeps
  them in `~/.local/state/longhand/zotero.json` by the library's version, so
  the library is read whole only when Zotero has changed it, and the Shelf
  still has its papers while Zotero is closed.
- **Projects.** Zotero's collections are playlists (a paper can be in
  several), so a project takes papers *from* collections, nothing is moved
  into a folder. A project's collections are those on a line of its file,
  `- Zotero: Adaptable Design; Thesis / Methods` (by name, path or key,
  the collections inside them too), else one named as the project or its
  tag. The line is the person's: the agent's rewrites of the file keep it.
- **The Shelf.** Those papers that have a PDF are on the project's Shelf,
  cited as Zotero has them ("Eckert and Clarkson 2003"), and open from
  Zotero's storage.
- **Marks.** A PDF Zotero keeps (`<data dir>/storage/<KEY>/…`, or a file it
  links to) takes highlights, questions and comments. They go to a reading
  note in the vault, never to Zotero or the PDF. The note is known by the
  attachment's key, since Zotero renames the file when the paper's details
  change:

      ---
      zotero: "ATTAAAAA"
      zotero-item: "ITEMAAAA"
      citekey: "eckert2003can"
      pdf: "zotero://open-pdf/library/items/ATTAAAAA"
      ---
      # Can Pahl and Beitz' systematic approach be a predictive model of designing?

      > Procedures are adapted to the task.
      > — [p. 1](zotero://open-pdf/library/items/ATTAAAAA?page=1) · 2026-12-06 ^h1

  Each mark's link opens Zotero at its page, from Obsidian as well. No
  path of this computer's is written in the vault, so the note works on
  every machine that has the library.
- **Citation keys.** Zotero's own Citation Key field, else a `Citation Key:`
  line in Extra (Better BibTeX's), else made: first author's surname, year,
  the title's first word past "a", "the", "on"…, a letter added when two
  papers would share one (`gero1996exploration`, `gero1996explorationa`).
  A key once given is the paper's for good: every key is pinned in the
  vault's `.longhand/citekeys.json` (`{"version": 1, "keys": {citekey:
  item key}}`, append-only, merged with the disk before each write, since
  the person's computers share the vault). So a paper added later never
  takes a key already written, a paper whose title or author is corrected
  keeps its key, and when Zotero is given a key of its own the paper still
  answers to the old one. `zotero.cite_index(cfg, lib)` is every key the
  library answers to; the export and the writing pane read keys through it
  and `zotero.pinned(cfg)`, never the file.
- **The agent.** The vault and Zotero's PDFs are what the agent sees
  (2026-12-08, Pedro's pick "Yes, any Zotero PDF"; "The agent and Zotero's
  PDFs" below). Any other PDF outside the vault is never given to it.
- **Any other PDF outside the vault** is read and shown, never marked, and
  `move` refuses a PDF Zotero keeps (move it in Zotero).
- **In the project's list** (2026-12-06, the design canvas's A + C + D):
  under the project's name, "101 papers · 8 to read · 14 to get · 79
  references" and a bar in three shades. The papers whose PDF is here are
  on the Shelf; the rest fold apart by what can be done next: **To get**
  (a PDF Zotero has on another computer, or lost with its address kept)
  and **References** (a DOI, a saved web page, a link, or nothing), each
  fold saying how it breaks down. One paper Zotero has twice or more (the
  same DOI, else the same title and year) is one row, "· 2 in Zotero",
  shown as its entry with the most to read.
- **A paper's card.** Picking a paper of To get or References puts its card
  over the middle: its authors, year, kind and venue, title, `[@key]`, what
  its PDF is in a sentence, where it was saved from, its DOI. Its buttons
  say their keys, and the keys stay in the list so ↑↓ walk the papers and
  the card follows: Enter its best action (download in Zotero, open the
  saved address, doi.org…), Alt+O shows it in Zotero, Alt+C copies its
  `[@key]` (Cmd+Opt+O, Cmd+Opt+C on a Mac). A click picks a row; a second
  click on it does Enter's.
- **Seeing it.** Settings → Notes → Zotero says whether Zotero answers,
  how much it holds, and which collection feeds which project;
  `longhand-read zotero` prints the same as JSON.
- **Config.** `"zotero": {"enabled": false}` never asks; `"dir"` names a data
  folder other than `~/Zotero`; `"url"` another API address.

## Citing while writing (2026-12-06)

The sketches are on the design canvas "Citing while writing": the key
(A), the source (B) or author and year (C). Pedro picked C for
readability (2026-12-06).

- **The form** is Pandoc's bracketed citation, which the export hands to
  Pandoc and Overleaf reads as `\cite`: `[@key]`, `[@key, p. 3]`,
  `[see @a; @b]`, `[-@a]` (the year alone). A bare `@word` is never one
  in the writing pane: `@` calls a project there, and people write
  handles and addresses. `[[x]]` is a file, `[@x]` a paper. Agreed with
  the export thread: the export reads a bare `@key` as a citation only
  when the library knows the key, and escapes any other `@`.
- **`[@`** opens a list under the line (`Cites.js`, `Page.updateCiteMention`)
  of every paper `longhand-read cites` gives: one row a paper (one Zotero
  has twice is one), its label, title and what it has (PDF here, PDF to
  get, reference). The note's projects' papers (by the `#tags` written in
  it) come first, under "In this note's projects". Every word typed must
  be in the key, an old key, the authors, the year or the title. Enter
  writes the key and closes the bracket when it was left open; Tab writes
  `, p. ` after it and stands there; Esc leaves the words as typed. Only
  typing opens it: the cursor walking into a citation does not.
- **One `@` for everything** (Pedro, 2026-12-06: "@, [@ and [[ … isn't
  that a really bad experience?"; "I would have @ for everything"). `@`
  lists the projects, then the papers (one letter typed; the note's
  projects' first), then the notes (two letters; not this note, not a
  project's own file), then "+ make #… a project". Enter writes each the
  way the file keeps it: `#tag`, `[@key]`, `[[note]]` (its path when two
  notes share the name); Tab on a paper writes `[@key, p. ]`. The file
  keeps the three apart, so the export and Obsidian read it as before;
  `[@` and `[[` still work for those who type them, and narrow the list.
- **Ranked** (`Mention.js`; canvas "One @: finding the right thing",
  sketch 2B, 2026-12-06): one list, best first, whatever the kind. A small
  word says the kind (what Enter writes), grey words say why a row is
  high. What lifts a row, strongest first: how well it matches (the start
  of a key, tag or name; the start of a word such as an author or a title
  word; letters inside a word; the letters in order, `@gero96`); already
  in this note (cited, linked, tagged: "cited above"); this note's
  projects ("in #tag": their papers, notes in their folder); lately (picked
  with `@`/`[@`, kept in `mentions-used.json` beside `projects-used.json`,
  fading over two weeks: "used 2h ago"); a note in this note's folder.
  Archived projects sink; the agent's files are left out. `@` alone offers
  only what this moment points at, then the projects. `[@` ranks the
  papers the same way.
- **Drawn** (Pedro's pick, sketch C, 2026-12-06), a citation reads as the
  paper will print it: "(Eckert and Clarkson 2003, p. 3)", "(see Gero
  1996; Dorst 2011)", the year alone for `-@`, in the citation colour (the
  theme's green, apart from a link's blue); a key the library does not
  have shows as written, faint. The editor's offsets are the file's, so
  every letter of the citation stays, drawn to nothing, the first one
  given the width of the reading (`Emph.citeHtml`, `citeWidth`), and the
  reading is drawn over that room (`NoteEditor`, `citeViews`). A click
  lands on the hidden letters and follows the citation. With the cursor
  in one it is drawn as written, and a line under it names the paper.
  Table cells draw a citation as its key in round brackets (sketch A).
- **Alt+Enter** (or a click) on a citation: its PDF opens here, at the
  page the citation names; a paper whose PDF is not here is shown in
  Zotero. Until the library is read, every key counts as known.
- **The vault's own bibliographies** (2026-12-06, a thesis's
  `references.bib` with its PDFs named by key, no Zotero): every entry of
  every .bib in the vault can be cited by its key (`zotero.cite_index`,
  `names.Bibs.papers`). A key Zotero has is Zotero's paper; an entry that
  is a paper Zotero has (DOI, else title and year) answers for it. Its PDF
  is the vault's one named by the key, nearest the .bib; its reading note
  and marks come with it. `@` offers such a paper instead of its reading
  notes, and a link to the reading notes or the PDF peeks as the paper.
  Export takes the entry's CSL from the .bib itself.
- **In the text** (2026-12-09): "Gero (1996) shows…", the name in the
  sentence and the year in brackets, is Pandoc's bare `@gero1996design`
  (`@key [p. 3]` adds the page: "Gero (1996, p. 3)"). In the `@` list,
  Shift+Enter on a paper, or a click on the "in the text" chip its row
  shows, writes it; in a `[@` list Shift+Enter turns the bracket into the
  bare key. Shift+F2 at a citation, or the peek card's "in the text" /
  "in brackets", switches one between the two forms (one key, no words
  before it). A bare `@` counts as a citation only once the library is
  read and only for a key it knows (`Cites.knowKeys`), so an e-mail
  address or a handle is never taken for one; it is drawn "Gero (1996)"
  like a bracketed one is drawn "(Gero 1996)". The export already reads
  a known bare key as narrative (`\citet` on Overleaf).

## Your reading in Zotero (2026-12-09)

Pedro's pick ("One note per paper + tags", 2026-12-09): what is read in
Longhand from a PDF Zotero keeps is written back into Zotero
(`agent/zoteronotes.py`, `longhand-read zotero-send`), so it is in the
library on every computer, on zotero.org and on the phone.

- **One note per paper**, a child note of the paper's item: the reading
  note's heading, what was written above the marks, then each mark in page
  order (its words, its page as a `zotero://open-pdf` link, its day, its
  comment; a question marked as one). It carries Zotero's automatic tag
  `Longhand`.
- **The paper's projects** (the reading note's tags) as automatic tags on
  the item, `#adaptable`; one Longhand added and the note no longer has is
  taken off again. The person's own tags are never touched, and Zotero's
  "Delete Automatic Tags in This Library" removes all of Longhand's.
- **When**: a few seconds after a mark, a comment or a tag changes (one
  write for several in a row), and on opening a paper whose reading is
  behind Zotero's (`Page.sendToZotero`). Settings, Notes, "Your reading in
  Zotero" turns it off.
- **Never over the person's words**: a note changed in Zotero since
  Longhand wrote it (by its words; its version moves with every sync) is
  left as it is, and one deleted there is not made again, until asked (a
  right click, or a click, on the foot's word; `--force`).
- **Seen** in the PDF's foot: "in Zotero ✓" (a click shows the note in
  Zotero), "writing it into Zotero…", "not in Zotero yet" (Zotero closed:
  its tip says why, a click tries again), "its Zotero note was changed
  there: kept", "its Zotero note was deleted: write it again".
- **Kept** in the vault, `.longhand/zotero-notes.json` ({"version": 1,
  "notes": {attachment key: {item, note, seen, hash, tags, state, at}}}),
  so the other computers update the same note.

## PDFs Zotero does not have (2026-12-09)

A PDF in the vault that no Zotero library and no .bib knows is given a key
of its own (`agent/pdfkeys.py`), made as Zotero's are (`gero1990design`),
from what the paper is: its record at doi.org, by the DOI the PDF names.

- **Where the DOI comes from**: one the person gives (pasted into the
  PDF's foot, or a `doi:` line in its reading note), else the PDF's own
  details (pdfinfo's Subject, Keywords) and its first two pages. A DOI
  found on the pages is taken only when the record's title is on them, so
  a reference's DOI is never taken for the paper's.
- **When**: in the background, as the PDF opens or as its project lists
  it (`Page.lookupPdfKeys`, `longhand-read pdf-keys`), once; a PDF is
  looked at again only when its file changes, its note names a new DOI,
  or doi.org could not be reached (after an hour).
- **Kept** in the vault, `.longhand/papers.json` ({"version": 1, "papers":
  {pdf: {how, doi, csl, size, at, said}}}), so the other computers cite it
  the same without asking, and the export hands citeproc its record. The
  key is pinned in `.longhand/citekeys.json` to `doi:<DOI>`, so a PDF moved
  or renamed keeps it. A paper Zotero or a .bib has is cited by that key,
  never given a second.
- **Seen** in the PDF's foot: `@gero1990design` (a click copies
  `[@gero1990design]`, its tip says what it was found to be), "finding
  its citation key…", or "no citation key: give its DOI", a click on which
  opens a box to paste the DOI or the article's link into. A right click
  on a key gives a paper taken for another its right DOI. The project's
  rows and the PDF's name read as its record has it ("Gero 1990"), and `@`
  offers it like any paper.

## What a real library holds (seen 2026-12-06)

Pedro's library on xmg: 164 items, 77 attachments, of which 28 are PDFs,
48 web-page snapshots (HTML), 1 image and 5 bare links; only 8 of the 28
PDFs are on that computer; its one collection holds 113 papers, 8 of them
with their PDF here. Every paper of a linked collection is listed, by what
it has (`zotero.where`); the first on the Shelf, the rest in a fold after
it, "In Zotero · N with no PDF here", each saying what it has:

| State | What Zotero has | In the project | Enter |
|---|---|---|---|
| PDF here | a PDF attachment, its file in `storage/<KEY>/` | Shelf | opens in Longhand, takes marks |
| PDF not downloaded | a PDF attachment, the file still on zotero.org or another machine (synced metadata, "download files as needed") | the fold, first | `zotero://open-pdf/…`: Zotero fetches it; it is on the Shelf the next time the project opens |
| PDF lost | a PDF attachment with no file anywhere (no `md5`: never uploaded by the computer that saved it; all 20 missing on xmg were this) | the fold | where it was saved from: Zotero cannot download what it never had |
| Saved web page | an HTML snapshot | the fold | where it was saved from |
| Link | a URL attachment (`linked_url`) | the fold | the link |
| DOI only | no attachment, a DOI (its field, Extra or URL) | the fold | doi.org |
| Nothing | no attachment, no DOI | the fold | the item in Zotero (`zotero://select/…`) |

Settings counts the PDFs on this computer apart from all of them. Nothing
about the library is written into the project's file: Longhand lists it
as it is each time (a hand-made list there went stale at once).

Citing does not need the PDF: every state above can be cited by its key
once `[@citekey]` lands. Reading and marking needs the file here.

## Getting a PDF (2026-12-06)

Pedro: "what happens after the person downloads it? We need to create the
perfect interaction all the way." His rule (the decision card): **the PDF
goes where the paper's record lives.** A paper Zotero has gets its PDF in
Zotero, on its own item, so Zotero shows it at once, syncs it to his other
computers and there is one copy; a paper with no Zotero item would get it
in the vault. It is the Obsidian rule for reading (Longhand works with or
without it), not for writing: Zotero is a database, so Longhand never
copies a file into its storage or touches `zotero.sqlite`. It writes through
Zotero 10's local API, which asks the person once in Zotero's own dialog
("Always Allow"; the key is kept in the state folder, `zotero-key.json`).

Enter on a paper of To get or References (agent/getpdf.py,
`longhand-read zotero-get --item KEY`):

1. **Get it**, with no browser: the address its lost PDF was saved from,
   the item's own address, then a free copy found by its DOI (OpenAlex and
   Europe PMC; Pedro: "absolutely yes"; only the DOI is sent, and
   `"zotero": {"freeCopies": false}` sends nothing), then doi.org, the
   publisher, which on a university's network or VPN gives a subscription
   PDF too (Pedro's access is his university's VPN, not a proxy link, so the
   card says to connect it and Try again). A landing page is read for the PDF
   it names (`citation_pdf_url`).
2. **Check it is this paper**: its DOI, or most of its title, on its first
   two pages. Another paper's PDF, or a sign-in page saved as .pdf, is never
   filed; a scan with no words is asked about ("Is it this paper?", with
   "Look at it first").
3. **Put it into Zotero**: on the attachment Zotero lost the file of (it is
   filled in, no second one), else on a new attachment under the item,
   named "Surname - Year - Title.pdf".
4. **It opens at once** (Pedro: "ok"), and the paper is on the Shelf.

While it is being got, the card shows only its steps, ✓ done, ✱ now, ○ to
come, and nothing to press (Pedro, after the first real one: "as soon as it
says getting, all the other buttons can disappear"). The first time, Zotero's
own dialog asks whether Longhand may add files; it opens in Zotero's window,
behind the page, so the card says so in red and Zotero is brought forward
(`zotero-get --progress` prints each step as it starts, "ask" among them).

Only the person can get it (a sign-in, a library's proxy): the card says
so, the address opens in their own browser, and Longhand looks in Downloads
every few seconds (`zotero-wait`, for 20 minutes) for a PDF that is this
paper, which goes through 2–4 and is **moved out of Downloads, not copied**.
Alt+B does that from the start. No password is ever given to Longhand or an
agent. A paper Zotero has on another computer needs none of this: Enter
opens it in Zotero, which downloads it, and the project is read again for
two minutes so it moves to the Shelf.

**All of To get at once** (2026-12-08, Pedro: "go ahead"). `Alt+A`
inside a project (or "Get all of To get" on a To get paper's card) gets
every PDF of To get as Enter gets one (`getpdf.get_all`, `longhand-read
zotero-get-all --items A,B,…`): three papers looked for at once, the
library read once, Zotero written one at a time (its dialog, the first
time, asks once; the others wait). Nothing opens while it runs: no PDF, no
browser. Each row says how it goes ("getting…"), the To get fold counts
("getting 4 of 14…"), and a paper got moves to the Shelf as it comes. One
line says the end: "11 PDFs into Zotero and on the Shelf · 3 need your
browser: Enter on each · 2 Zotero keeps on another computer: open them
there". A paper only the person can get waits with "needs your browser:
Enter", and Enter then does what it does for one (its page in the
browser, Downloads watched). A PDF Zotero keeps on another computer is
never fetched from the web (a second copy in Zotero): Zotero downloads it
when it is opened there.

**Finding it by hand** (2026-12-06, Pedro: "facilitate people to get the
article themselves if 'get the PDF' does not work"). A site that turns a
program away says so ("europepmc.org turned Longhand away (it answered
403)"), never a guessed sign-in. The browser then opens where a person
gets it: PubMed Central's page for a paper there (free), else the article's
own page (its DOI), never an address that just failed, and the card adds
the ways to find it: Search Google Scholar (Alt+G), Copy title (Alt+T),
Copy DOI (Alt+D), the article's page (Alt+B). A click on the title copies
it, a click on the DOI or the saved address opens it. Whatever way the
PDF is downloaded, Downloads is watched and it goes into Zotero. A paper
in PubMed Central is also tried at Europe PMC's own PDF renderer and PMC's
(Zotero had saved Europe PMC's `?pdf=render`, which failed in the browser
too); PMC's own page puts a browser check before the file, which Longhand
does not get around.

**A project's own .bib** (2026-12-08, Pedro's pick: "any .bib in its
folder"). A paper may have no Zotero item at all: a thesis written before
Zotero, with a `references.bib` and its PDFs named by key. Every .bib in
the project's folder (`Folder:` line, else `projects/<tag>`) is read, and
its papers are the project's like a Zotero collection's: one whose PDF is
in the vault (named by its key) is on the Shelf already; one with a DOI or
a `url` is in To get; one with neither is a reference. A paper Zotero also
has (the same DOI, else title and year) is listed once, as Zotero's. Enter
or `Alt+A` gets its PDF as for a Zotero paper (the same fetching, checking
and browser fallback, `zotero-get --item bib:<key>`), and the rule puts it
where the paper's record lives: beside the .bib, in the folder most of its
other PDFs are in, else the .bib's own, named `<key>.pdf`. It is then one of
the folder's PDFs; nothing is written into the .bib. The end line counts
them apart: "1 PDF saved beside its bibliography and on the Shelf".

## The agent and Zotero's PDFs (2026-12-08)

Pedro's pick on the card ("Yes, any Zotero PDF"): a PDF Zotero keeps has
its chat as one of the vault has, and the agent may read the project's
other Zotero PDFs when a question needs them. Read-only, always.

- **Its chat.** A Zotero PDF open in the middle (or beside) is the paper's
  room as any other: marks, questions, Ctrl+Enter. The chat is kept as
  `zotero:<attachment key>` (`notes/<md5 of that>.json`), not by the file's
  path, which is another on each computer, so it follows the paper from
  one machine to the other. The runner (`longhand-agent note --file
  zotero:KEY`) finds the file through `zotero.pdf_path`; a paper whose PDF
  is not on this computer is refused before any model is asked.
- **What the agent is told.** The paper by Zotero's name and its key
  (`[@key]`), its project (its collection's when no reading note tags it),
  its marks, what was marked in Zotero's own reader, and the project's
  other papers Zotero keeps here, as `zotero:<key>` and their names. It
  asks to read one with `read {"file": "zotero:KEY"}`; one of another
  project's is refused. The file's place on the computer is never said.
  Its words go through the same masking and secret check as a vault PDF.
- **Zotero's own annotations** (`zotero.annotations`, from
  `items/<attachment>/children?itemType=annotation`; `longhand-read state`
  turns them into page marks with each page's height): highlights and
  underlines, notes and text on the page. They are drawn on the page under
  Longhand's marks in Zotero's colour, lighter and underlined, and a hover
  says "in Zotero … read-only here, changed in Zotero". Ink and image
  annotations have no words and are not drawn. Kept as last read
  (`~/.local/state/longhand/zotero-annotations/`), so they show with
  Zotero closed. Never written, never turned into Longhand marks.
- **Any other PDF outside the vault** still has no chat.

## Adding a paper (2026-12-08)

`Alt+N` inside the project (or Enter on its "Add a paper" row, shown
where the project's papers come from Zotero) opens a card over the middle
with a field: paste a paper's DOI, an arXiv id or a link to the article
there. One copied before the key fills the field by itself. Longhand
looks it up as soon as it reads as a paper's (`zotero-add --look`, which
writes nothing) and says what it found: its title, who, when, where it was
published, where it goes (a new item in the project's collection, or the
item Zotero has filed there too) and what happens to its PDF. Enter adds
it, as Zotero's "Add Item by Identifier" would, with the record the card
showed (`--csl`, not looked up twice); its steps tick on the card (found,
Zotero's question if it asks, added, its PDF got as for a paper of To get,
opened), and the card goes once the PDF opens. Esc closes it at any time;
what was started goes on, said in the hint line.

The first version (2026-12-08) read the clipboard and said nothing but a
hint. Pedro, 2026-12-09: "i don't see how the interface helps me visualize
any of that", "but where do I paste the DOI?" (design canvas:
https://claude.ai/artifact/68CAvXDBRDDWkB1MVuLhuq).

- **What it is found by** (`agent/addpaper.py`): a DOI, bare or inside an
  address (`doi.org/…`, a publisher's `…/doi/full/10.…`, a `.pdf` link
  named by it), gives the record from doi.org as CSL JSON (content
  negotiation, any registry); an arXiv address or id, arXiv's own DOI
  (`10.48550/arXiv.<id>`); any other address, the page's own DOI
  (`citation_doi`, `dc.identifier`, the tags Zotero reads), else the page
  as a web page, by its title. Only the DOI goes to doi.org, and the
  address to its own site.
- **Into Zotero**: the record becomes an item of its Zotero type with only
  the fields that type has (a DOI a type has no field for goes in Extra,
  as `DOI: …`, Zotero's own way), written through the local API with the
  same "Always Allow" as getting a PDF.
- **Never twice**: a paper the project has already (its DOI, else its
  title and year) is said and picked; one Zotero has in another collection
  is filed into the project's too (PATCH of its collections, its others
  kept: a collection is a playlist).
- A project with no Zotero collection is told how to link one (`- Zotero:`
  line). Adding to a project's own `.bib` is not done yet.
- **Just added**: a paper added or filed this way is listed for a week in
  a "Just added" fold above the Shelf (open until folded), newest first,
  each saying where it is now (on the Shelf, being read, to get, in
  References), how it came (new in Zotero, or was in your Zotero, filed
  here) and when. Kept in `~/.local/state/longhand/zotero-added.json` by
  project; `papers` says it on a row as `zotero.added` {at, how}.
- `longhand-read zotero-add --tag T --text … [--look] [--csl JSON]
  [--progress]`: `--look` gives {state: new, elsewhere, there; found
  {title, authors, year, venue, kind, doi}, collection, item, where,
  citekey, pdf, csl} and writes nothing; otherwise steps `look`, `ask`
  (Zotero's dialog), `add`, then {state: added, filed, there, nothing,
  failed, refused; item, title, label, collection}.

The cards, audited (2026-12-09):

- **They fit the window.** The Zotero card and the add-paper card are as
  tall as the window allows and scroll past that. The facts' hover hints
  show (they were written but never drawn).
- **A slow fetch can be called off.** While a PDF is being looked for, the
  card's one button is Stop (`Esc`), and Esc in the project's lists does
  the same. Once Zotero has been asked, or something added or opened, it
  is no longer stopped: that would leave half of it done. Closing the
  add-paper card while it still looks a paper up ends the look.
- **Add another.** Once a paper is added, or found to be there already,
  `Alt+N` (or "Add another") empties the field for the next.
- A click outside the add-paper card already closed it.
- **Not built: finding a paper by its title.** It would need a search
  service (Crossref's, by title and first author), and so far only the
  DOI goes to doi.org, on purpose. Sketch: `addpaper.look` given words
  that are not an address asks Crossref's `/works?query.bibliographic=`
  for five, and the card lists them to pick with ↑↓; Settings would say
  that the words typed go to Crossref.

## What to tidy in Zotero (2026-12-08)

Zotero is the person's database, so Longhand says what a paper's record
lacks and never fixes it. `zotero.tidy` names it in a few words: in Zotero
twice (or more: the same DOI, else the same title and year), no author, no
year, no title, and no DOI for a journal article, conference paper or
preprint (the DOI is what finds its PDF and tells two entries apart). A
project lists those papers again in a fold of their own, **To tidy in
Zotero** ("To tidy in Zotero · 12 · 9 twice, 3 no year"), each row saying
what it lacks; the paper's card has a "To tidy" line saying where to fix it
(Zotero's Duplicate Items merges two entries) and `Alt+O` shows it in
Zotero. Once fixed there, the next read of the library drops it. A paper of
the project's own .bib is never listed: it is the person's file, not
Zotero's.

## Citations on export (2026-12-06)

The export (README, "Handing a note in as a PDF") sets a section's
`[@key]` citations in a style and adds a list of the papers cited
(`agent/cites.py`). Decided with Pedro that day, design in the "Export
papers with bibliographies" doc:

- **One formatter**, pandoc's citeproc, for the PDF and for Word: the CSL
  styles Zotero uses, so a paper is cited as Zotero would cite it.
- **Which `@` is a citation**: the contract above ("Citation keys"). On
  export every key is written as its paper's key now, so a paper cited by
  an old pinned key and by its new one is one entry of the list; a bare
  `@word` that is no key is escaped, never printed as "(word?)"; nothing
  in code, a link's address or a URL is read.
- **The papers' details** are Zotero's CSL JSON, asked for by item key
  (`items?itemKey=…&include=csljson`, 50 a request), kept in
  `~/.local/state/longhand/zotero-csl.json` with the library's version:
  asked again only when the library moved, and used as kept while Zotero
  is closed. A paper never asked for (Zotero closed since it was added)
  is cited from Longhand's own copy of the library (`thin`), said so.
- **The style**: the project's `- Style:` line (the person's, kept through
  the agent's rewrites), else `export.style`, else `apa`; a name is looked
  for in Zotero's `styles/` folder first, then `agent/styles/`; a path to a
  `.csl` works too. None found: pandoc's own Chicago author-date, said so.
- **The list** goes under the section's own heading for it (References,
  Bibliography, Literatur, Quellen…), else at the end under one titled in
  `export.lang`'s language.
- **What the sheet shows**: `--list`'s `cites` (count, papers, style,
  unknown keys, Zotero's state); "W" switches the file between PDF and
  Word.

**The PDF engine (2026-12-06, Pedro's pick)**: Typst in place of
xelatex, so a PDF needs no TeX install. `agent/engines.py` pins Typst
0.15.1 and pandoc 3.10.1 per OS and CPU with their SHA-256, and fetches
both from their GitHub releases the first time a PDF is written (about
50 MB together; the sheet says so while it fetches) into
`~/.local/share/longhand/engines/` (the OS's data folder elsewhere,
`$LONGHAND_ENGINES` to move it). A download whose checksum differs is
never run. pandoc writes the note as Typst (`-t typst-citations`, so the
citations are citeproc's text) into `agent/export.typst`, which draws both
looks from `-V lh-*` colours; Typst sets the page with the page's own
Adwaita Sans cuts on its font path. Word takes PATH's pandoc when there is
one. CI fetches the real engines and makes real PDFs
(`LONGHAND_ENGINE_TEST=1`, `tests/test_engines.py`, `test_export`,
`test_cites`); the page test never fetches (`LONGHAND_NO_FETCH`).

**Overleaf (2026-12-08)**: `W` steps PDF → Word → a `.zip` Overleaf's
Upload Project takes (`--to overleaf`, `export._overleaf`). `main.tex` is
pandoc's LaTeX with `--natbib`, so `[@key]` is `\citep`, a bare known
`@key` is `\citet`, `[-@key]` is `\citeyearpar`; a key Longhand does not
know stays and LaTeX prints "?" (the sheet names it, as for a PDF).
`references.bib` is the same CSL JSON through pandoc's BibTeX writer
(`cites.bibtex`), with the DOI and address it leaves out put back. The
list goes at the end, under the section's own References/Literatur
heading's words (`biblio-title`), never an empty section of that name.
The BibTeX style is the CSL style's nearest (`cites.natbib_style`):
numeric → `unsrtnat` with natbib's `numbers`, APA → `apalike`, else
`plainnat`. Arrows and a few signs a note holds (→ ≈ × …) are mapped to
LaTeX's own (`newunicodechar`), so pdfLaTeX, Overleaf's default, compiles
it; checked with pdfLaTeX and XeLaTeX. Pictures LaTeX places (PNG, JPG,
PDF) go beside `main.tex`; an SVG or WebP is left out, its caption kept,
and said. After writing, the page opens Overleaf's projects
(`export.overleaf`, for a university's Overleaf). Still to come: git sync
with an Overleaf project (a paid feature on overleaf.com), and a journal's
own template.

## Next

1. ~~One key for the whole of To get~~: done ("All of To get at once"
   above), and for a paper of the project's own .bib too ("A project's
   own .bib").
2. ~~Pointing at what needs tidying in Zotero~~: done ("What to tidy in
   Zotero" below).
3. ~~`[@citekey]` citations while writing~~: done, "Citing while writing"
   above.
4. ~~A bibliography on export~~: done for PDF (Typst), Word and the
   Overleaf `.zip` ("Citations on export" above).
5. ~~Whether the agent may read Zotero's PDFs, and Zotero's own
   annotations shown beside Longhand's marks~~: done ("The agent and
   Zotero's PDFs").
6. ~~Writing back (notes or tags into Zotero)~~: done, "Your reading in Zotero".
7. ~~In-text citations~~: done, "In the text" under "Citing while writing".
8. ~~Citation keys for PDFs that Zotero does not have~~: done, "PDFs Zotero does not have".
9. A paper added by its title: not built, sketched under "Adding a
   paper" (plan.md, item 30).