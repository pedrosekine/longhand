import QtQuick
import QtTest
import "../plugin-page/ProjectView.js" as PV

// A project's view: its page, open loops, then this week under its page
// (writing and reading together), the days before folded, then the shelf
// and the files folded (2026-11-16; this week, 2026-11-21).
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_projectview.qml
TestCase {
  name: "ProjectView"

  readonly property var sections: [
    { date: "2026-11-14", line: 2, heading: "", title: "Finish the Themenvorschlag",
      boxes: [{ line: 2, text: "Finish the Themenvorschlag #thesis 📅 2026-11-16 ^d61", state: " " }] },
    { date: "2026-11-10", line: 2, heading: "", title: "Revise it",
      boxes: [{ line: 2, text: "Revise it #thesis ✅ 2026-11-14", state: "x" }] },
    { date: "2026-11-05", line: 4, heading: "# Bernd Meeting #thesis", title: "Bernd Meeting", boxes: [] }
  ]
  readonly property var papers: [
    { pdf: "lit/moser2026.pdf", title: "moser2026", kind: "paper",
      cite: { authors: "Moser et al.", year: "2026", title: "Identifying environmental stress" },
      days: { "2026-11-15": { h: 10, q: 6 }, "2026-11-16": { h: 2, q: 0 } },
      questions: [{ id: "h3", page: 1, text: "urban cycling", note: "" }, { id: "h13", page: 2, text: "Getis-Ord Gi", note: "what?" }] },
    { pdf: "lit/zeile2016.pdf", title: "zeile2016", kind: "paper", cite: { authors: "Zeile et al.", year: "2016", title: "Urban emotions" }, days: {}, questions: [] },
    { pdf: "lit/fox2011.pdf", title: "fox2011", kind: "paper", cite: {}, days: {}, questions: [] },
    { pdf: "proposal/proposal.pdf", title: "proposal", kind: "document", days: {}, questions: [] },
    { pdf: "lit/gone.pdf", title: "gone", kind: "paper", missing: true, days: { "2026-11-01": { h: 1, q: 0 } }, questions: [] }
  ]

  // A Saturday: its week is Monday 16 to Sunday 22 November.
  readonly property var at: ({ today: "2026-11-21", name: "Master Thesis" })
  function at2(extra) { return Object.assign({}, at, extra || {}) }
  function kinds(rows) { return rows.map(function (r) { return r.kind }) }

  function test_page_open_this_week_then_folds() {
    var r = PV.rows(sections, papers, [], at)
    compare(kinds(r), ["page", "cap", "box", "question", "question", "cap", "page", "read", "fold", "fold", "fold"])
    compare([r[0].key, r[0].act], ["page:project", "listPage"])
    compare(r[1].text, "OPEN · 3")
    compare(r[2].text, "Finish the Themenvorschlag #thesis")
    compare(r[3].label, "Moser et al. 2026")
    compare(r[5].text, "THIS WEEK · 16–22 NOV")
    compare([r[6].key, r[6].act], ["page:week", "listWeek"])
  }

  function test_the_week_page_says_what_is_in_it() {
    var r = PV.rows(sections, papers, [], at)
    compare(r[6].said, "1 paper read · 2 questions to bring")
    // A section of the week with boxes ticked: counted as done.
    var done = [{ date: "2026-11-17", line: 2, heading: "", title: "Ask Bernd", done: 2, open: 0,
                  boxes: [{ line: 2, text: "Ask Bernd #thesis", state: "x" }, { line: 3, text: "Book the room #thesis", state: "x" }] }]
    compare(PV.rows(done, [], [], at)[2].said, "2 done")
    compare(PV.rows([sections[2]], [], [], at)[2].said, "nothing written or read yet")
  }

  function test_only_this_week_shows_the_rest_folds_by_name() {
    var r = PV.rows(sections, papers, [], at)
    var week = r.filter(function (x) { return x.kind === "read" || x.kind === "section" })
    compare(week.map(function (x) { return x.day }), ["2026-11-16"])
    compare(week[0].said, "2 highlights")
    var fold = r.filter(function (x) { return x.fold === "earlier" })[0]
    compare(fold.text, "Earlier · 3 days · Bernd Meeting")
    r = PV.rows(sections, papers, [], at2({ earlier: true }))
    var all = r.filter(function (x) { return x.kind === "read" || x.kind === "section" })
    // 14 Nov holds only an open box, already in OPEN: not twice.
    compare(all.map(function (x) { return x.day }), ["2026-11-16", "2026-11-15", "2026-11-10", "2026-11-05"])
    compare(all[1].said, "10 highlights, 6 questions")
    compare(r.filter(function (x) { return x.fold === "earlier" })[0].text, "Earlier · 3 days")
  }

  function test_the_week_runs_monday_to_sunday() {
    compare(PV.weekOf("2026-11-21"), { from: "2026-11-16", to: "2026-11-22", said: "16–22 Nov" })
    compare(PV.weekOf("2026-11-16").from, "2026-11-16")
    compare(PV.weekOf("2026-11-22").to, "2026-11-22")
    compare(PV.weekOf("2026-12-02"), { from: "2026-11-30", to: "2026-12-06", said: "30 Nov – 6 Dec" })
    compare(PV.weekOf("2027-01-01").from, "2026-12-28")
  }

  function test_a_missing_paper_is_left_out() {
    var r = PV.rows(sections, papers, [], at2({ earlier: true }))
    verify(!r.some(function (x) { return x.paper && x.paper.pdf === "lit/gone.pdf" }))
  }

  function test_folds_open_with_their_rows() {
    var r = PV.rows(sections, papers, [{ name: "Syllabus", path: "/v/projects/x/docs/Syllabus.pdf" }], at2({ shelf: true, files: true }))
    var shelf = r.filter(function (x) { return x.kind === "paper" })
    compare(shelf.map(function (x) { return x.label }), ["fox2011", "Zeile et al. 2016"])
    compare(r.filter(function (x) { return x.kind === "doc" }).map(function (x) { return x.name }), ["proposal", "Syllabus"])
    compare(r.filter(function (x) { return x.kind === "fold" }).map(function (x) { return x.text }),
            ["Earlier · 3 days · Bernd Meeting", "Shelf · 2 not begun", "Files · 2"])
  }

  // A Zotero collection's papers with no PDF here (2026-12-06): folded
  // after the shelf, the not-downloaded first, each saying what it has.
  function test_zotero_papers_with_no_pdf_here_fold_apart() {
    // 2026-12-06 (Pedro's pick A + C): by what can be done next. To get: a
    // PDF Zotero has elsewhere or lost; References: no file at all.
    function zp(item, authors, year, state, group, copies) {
      return { pdf: "", title: "T " + item, kind: "paper", days: {}, questions: [],
               cite: { authors: authors, year: year, title: "T " + item },
               zotero: { item: item, state: state, group: group, say: "says " + state, copies: copies || 1 } }
    }
    var z = papers.concat([zp("ITEMIIII", "Dorst", "2011", "doi", "refs"),
                           zp("ITEMHHHH", "Cross", "2001", "elsewhere", "get", 2),
                           zp("ITEMLLLL", "Abel", "2019", "lost", "get"),
                           zp("ITEMJJJJ", "Baer", "2015", "page", "refs"),
                           zp("ITEMKKKK", "Ames", "2010", "doi", "refs")])
    var r = PV.rows(sections, z, [], at)
    compare(r.filter(function (x) { return x.fold === "get" })[0].text, "To get · 2 · 1 not downloaded, 1 lost, address kept")
    compare(r.filter(function (x) { return x.fold === "refs" })[0].text, "References · 3 · 2 DOI, 1 web page")
    verify(!r.some(function (x) { return x.away }))
    compare(r.filter(function (x) { return x.fold === "shelf" })[0].text, "Shelf · 2 not begun")
    r = PV.rows(sections, z, [], at2({ get: true, refs: true }))
    var away = r.filter(function (x) { return x.away })
    compare(away.map(function (x) { return x.label }), ["Cross 2001 · 2 in Zotero", "Abel 2019", "Baer 2015", "Ames 2010", "Dorst 2011"])
    compare(away.map(function (x) { return x.key }), ["z:ITEMHHHH", "z:ITEMLLLL", "z:ITEMJJJJ", "z:ITEMKKKK", "z:ITEMIIII"])
    compare(away[4].title, "says doi · T ITEMIIII")
    // The folds in their order: to get before references.
    var folds = r.filter(function (x) { return x.kind === "fold" }).map(function (x) { return x.fold })
    verify(folds.indexOf("get") < folds.indexOf("refs"))
    var c = PV.paperCounts(z)
    compare([c.all, c.here, c.get, c.refs], [8, 3, 2, 3])
  }

  function test_just_added_shows_where_each_went() {
    // 2026-12-09: papers added with Alt+N this past week, newest first,
    // open until folded, each saying where it is now and how it came.
    function zp(item, authors, state, group, added, pdf) {
      return { pdf: pdf || "", title: "T " + item, kind: "paper", days: {}, questions: [],
               cite: { authors: authors, year: "2018", title: "T " + item },
               zotero: { item: item, state: state, group: group, say: "says " + state, copies: 1, added: added } }
    }
    var noon = Date.parse(at.today + "T12:00:00") / 1000
    var z = papers.concat([zp("ITEMAAAA", "Koren", "doi", "refs", { at: noon, how: "added" }),
                           zp("ITEMBBBB", "Gu", "here", "shelf", { at: noon - 86400, how: "filed" }, "/z/b.pdf"),
                           zp("ITEMCCCC", "Abel", "lost", "get", { at: noon - 3 * 86400, how: "added" }),
                           zp("ITEMDDDD", "Cross", "doi", "refs", null)])
    var r = PV.rows(sections, z, [], at)
    var fold = r.filter(function (x) { return x.fold === "added" })[0]
    compare(fold.text, "Just added · 3")
    verify(fold.open)
    var n = r.filter(function (x) { return x.added })
    compare(n.map(function (x) { return x.key }), ["n:ITEMAAAA", "n:ITEMBBBB", "n:ITEMCCCC"])
    compare(n.map(function (x) { return x.title }), ["in References · new in Zotero · today",
                                                     "on the Shelf · was in your Zotero, filed here · yesterday",
                                                     "to get · new in Zotero · 3 days ago"])
    compare(n.map(function (x) { return x.away }), [true, false, true])
    // Before the Shelf; folded, its papers go.
    var folds = r.filter(function (x) { return x.kind === "fold" }).map(function (x) { return x.fold })
    verify(folds.indexOf("added") < folds.indexOf("shelf"))
    verify(!PV.rows(sections, z, [], at2({ added: false })).some(function (x) { return x.added }))
    verify(!PV.rows(sections, papers, [], at).some(function (x) { return x.fold === "added" }))
    // Alt+N offered as a row of its own where the papers come from Zotero.
    var add = r.filter(function (x) { return x.key === "page:add" })[0]
    compare(add.act, "listAddPaper")
    verify(r.indexOf(add) < r.indexOf(fold))
    verify(!PV.rows(sections, papers, [], at).some(function (x) { return x.key === "page:add" }))
    // …and where its Zotero collection is still empty (longhand-read's hasZotero).
    verify(PV.rows(sections, [], [], at2({ zotero: true })).some(function (x) { return x.key === "page:add" }))
  }

  function test_what_to_tidy_in_zotero_folds_apart() {
    // 2026-12-08 (Next 2): papers whose record lacks something, listed
    // again in a fold of their own, each saying what; none, no fold.
    function zp(item, authors, state, group, tidy, pdf) {
      return { pdf: pdf || "", title: "T " + item, kind: "paper", days: {}, questions: [],
               cite: { authors: authors, year: "2011", title: "T " + item },
               zotero: { item: item, state: state, group: group, say: "says " + state, copies: 1, tidy: tidy } }
    }
    var z = papers.concat([zp("ITEMAAAA", "Dorst", "doi", "refs", ["in Zotero twice", "no year"]),
                           zp("ITEMBBBB", "", "lost", "get", ["no author", "no year"]),
                           zp("ITEMCCCC", "Cross", "here", "shelf", ["in Zotero 3 times"], "/z/c.pdf"),
                           zp("ITEMDDDD", "Abel", "doi", "refs", [])])
    var r = PV.rows(sections, z, [], at)
    compare(r.filter(function (x) { return x.fold === "tidy" })[0].text, "To tidy in Zotero · 3 · 2 no year, 2 twice, 1 no author")
    verify(!r.some(function (x) { return x.tidy }))
    r = PV.rows(sections, z, [], at2({ tidy: true }))
    var t = r.filter(function (x) { return x.tidy })
    compare(t.map(function (x) { return x.key }), ["t:ITEMCCCC", "t:ITEMAAAA", "t:ITEMBBBB"])
    compare(t.map(function (x) { return x.away }), [false, true, true])
    compare(t[1].title, "in Zotero twice, no year · T ITEMAAAA")
    // After the references, before the files.
    var folds = r.filter(function (x) { return x.kind === "fold" }).map(function (x) { return x.fold })
    verify(folds.indexOf("refs") < folds.indexOf("tidy"))
    verify(!PV.rows(sections, papers, [], at).some(function (x) { return x.fold === "tidy" }))
  }

  function test_a_filed_document_in_the_folder_is_listed_once() {
    // 2026-12-03: the folder's PDFs and the filed documents both named the
    // papers filed into the project's docs/, and Files said 4 for 2.
    var two = [{ pdf: "projects/respro/docs/Jones 2021.pdf", kind: "document", title: "Jones 2021" },
               { pdf: "projects/respro/docs/Wuchty.pdf", kind: "document", title: "Wuchty" }]
    var filed = [{ name: "Jones 2021", path: "/v/projects/respro/docs/Jones 2021.pdf" },
                 { name: "Wuchty", path: "/v/projects/respro/docs/Wuchty.pdf" },
                 { name: "Syllabus", path: "/v/Courses/respro/Syllabus.pdf" },
                 { name: "Not Jones", path: "/v/projects/respro/docs/Not Jones 2021.pdf" }]
    var r = PV.rows([], two, filed, at2({ files: true }))
    compare(r.filter(function (x) { return x.kind === "doc" }).map(function (x) { return x.name }),
            ["Jones 2021", "Wuchty", "Syllabus", "Not Jones"])
    compare(r.filter(function (x) { return x.fold === "files" })[0].text, "Files · 4")
    r = PV.rows([], two, filed.slice(0, 2), at2({ files: true }))
    compare(r.filter(function (x) { return x.fold === "files" })[0].text, "Files · 2")
  }

  function test_a_long_open_band_folds() {
    var many = []
    for (var i = 0; i < 9; i++) many.push({ id: "h" + i, page: 1, text: "q" + i, note: "" })
    var ps = [{ pdf: "a.pdf", title: "a", kind: "paper", cite: {}, days: { "2026-11-15": { h: 0, q: 9 } }, questions: many }]
    var r = PV.rows([], ps, [], at)
    compare(r.filter(function (x) { return x.kind === "question" }).length, 5)
    compare(r[7].text, "4 more open")
    r = PV.rows([], ps, [], at2({ open: true }))
    compare(r.filter(function (x) { return x.kind === "question" }).length, 9)
    compare(r[11].text, "fewer")
    compare(PV.rows([], [{ pdf: "b.pdf", kind: "paper", cite: {}, days: { "2026-11-15": { h: 0, q: 6 } },
                           questions: many.slice(0, 6) }], [], at).filter(function (x) { return x.kind === "question" }).length, 6)
  }

  function test_papers_read_the_same_day_the_last_read_first() {
    // Listed Z to A by file, as they come; saved Fox last, Resch first.
    var ps = [
      { pdf: "resch.pdf", kind: "paper", cite: { authors: "Resch et al.", year: "2020" }, last: "2026-11-20", saved: 100,
        days: { "2026-11-20": { h: 6, q: 0 } }, questions: [] },
      { pdf: "moser.pdf", kind: "paper", cite: { authors: "Moser et al.", year: "2023" }, last: "2026-11-20", saved: 200,
        days: { "2026-11-19": { h: 1, q: 0 }, "2026-11-20": { h: 6, q: 0 } }, questions: [] },
      { pdf: "fox.pdf", kind: "paper", cite: { authors: "Fox et al.", year: "2011" }, last: "2026-11-20", saved: 300,
        days: { "2026-11-20": { h: 5, q: 0 } }, questions: [] },
      { pdf: "zeile.pdf", kind: "paper", cite: { authors: "Zeile et al.", year: "2016" }, last: "2026-11-19", saved: 50,
        days: { "2026-11-19": { h: 4, q: 0 } }, questions: [] }]
    var read = PV.rows([], ps, [], at).filter(function (x) { return x.kind === "read" })
    compare(read.map(function (x) { return x.day + " " + x.label }),
            ["2026-11-20 Fox et al. 2011", "2026-11-20 Moser et al. 2023", "2026-11-20 Resch et al. 2020",
             // Moser's earlier day has no time of its own: after the one known.
             "2026-11-19 Zeile et al. 2016", "2026-11-19 Moser et al. 2023"])
  }

  function test_nothing_open_the_week_and_its_page_still() {
    compare(kinds(PV.rows([sections[2]], [], [], at)), ["page", "cap", "page", "fold"])
  }

  function test_nothing_at_all_only_its_pages() {
    var kinds = function (r) { return r.map(function (x) { return x.kind + (x.page ? ":" + x.page : "") }).join(" ") }
    compare(kinds(PV.rows([], [], [], at)), "page:project cap page:week")
    compare(kinds(PV.rows([], [papers[4]], [], at)), "page:project cap page:week")     // a missing paper is nothing
  }

  // A section's own boxes are in OPEN, each with its box, so Enter lands
  // on that line and not the first (2026-11-28).
  function test_a_sections_own_boxes_are_open_each_its_own() {
    var sec = { date: "2026-11-15", line: 2, heading: "# Seminar #thesis", title: "Seminar",
                tasks: [{ line: 3, text: "first", state: "x" }, { line: 4, text: "second", state: " " }, { line: 5, text: "third", state: " " }] }
    var open = PV.rows([sec], [], [], at).filter(function (x) { return x.kind === "box" })
    compare(open.map(function (x) { return x.box.text }), ["second", "third"])
    compare(open[1].key, "b:2026-11-15:5")
  }
  function test_the_same_heading_twice_a_day_two_rows() {
    var a = { date: "2026-11-18", line: 2, heading: "# Meeting #thesis", title: "Meeting" }
    var b = { date: "2026-11-18", line: 9, heading: "# Meeting #thesis", title: "Meeting" }
    var keys = PV.rows([a, b], [], [], at).filter(function (x) { return x.kind === "section" }).map(function (x) { return x.key })
    compare(keys.length, 2)
    verify(keys[0] !== keys[1])
  }
  function test_steps_skip_captions_and_hold_their_row() {
    var r = PV.rows(sections, papers, [], at)
    compare(PV.step(r, "", 1), r[2].key)              // opens on what is open, not on the page
    compare(PV.find(r, "nope").key, r[2].key)
    compare(PV.step(r, r[2].key, -1), "page:project") // its page one key up
    compare(PV.step(r, "page:project", -1), "page:project")   // the top holds
    compare(PV.step(r, r[4].key, 1), "page:week")     // over the "THIS WEEK" caption
    compare(PV.find(r, r[7].key).kind, "read")
    compare(PV.find([r[0]], "").key, "page:project")  // a page when there is nothing else
  }

  function test_future_week_sections_stay_visible() {
    var r = PV.rows([{ date: "2026-11-30", heading: "# Next week #thesis", line: 0, tasks: [] },
                     { date: "2026-11-18", heading: "# Today #thesis", line: 0, tasks: [] }],
                    [], [], { today: "2026-11-18" })
    var caps = r.filter(function (x) { return x.kind === "cap" }).map(function (x) { return x.text })
    compare(caps[0], "UPCOMING")
    var days = r.filter(function (x) { return x.kind === "section" }).map(function (x) { return x.day })
    compare(days, ["2026-11-30", "2026-11-18"])
  }
}
