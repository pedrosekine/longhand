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
- **The agent.** The vault is what the agent sees. A PDF outside it, a
  Zotero one included, is read and marked in Longhand but never given to
  the agent, so a Zotero paper has no chat of its own yet.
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

Next for export: Typst in place of xelatex (decided 2026-12-06: fetched
pinned with its own pandoc on the first PDF export, the two looks ported),
then a `.zip` for Overleaf (`main.tex` with natbib's `\cite`, a `.bib`
from the same CSL data); Overleaf's git sync only where Pedro has it (a
paid feature on overleaf.com).

## Next

1. One key to get every PDF of "To get" that can be fetched, once it is
   decided where a fetched PDF goes (Zotero's storage, Zotero's own "Find
   Available PDF", or the vault), and a lookup of free copies for papers
   known only by their DOI.
2. Pointing at what needs tidying in Zotero (the same paper twice, no
   author or year), without writing to it.
3. `[@citekey]` citations while writing, distinct from `[[links]]` (a link
   is a file, a citation is a paper), offered from the library.
4. A bibliography on export: built for PDF and Word (above); Typst and
   the Overleaf `.zip`, where every citation is `\cite`, next.
5. Whether the agent may read Zotero's PDFs, and Zotero's own annotations
   shown beside Longhand's marks.
6. Writing back (notes or tags into Zotero), only if it earns its place.
