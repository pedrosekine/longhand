import QtQuick
import QtTest
import "../plugin-page/Next.js" as Next
import "../plugin-page/Say.js" as Say

// What's next: the dashboard's rows, in the order they ask something of
// you (Next.js, moved out of Page.qml on 2026-10-30).
// "Now" is fixed: Tuesday 13 October 2026, 08:57.
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_next.qml
TestCase {
  name: "Next"
  readonly property var now: new Date(2026, 9, 13, 8, 57, 30)
  readonly property var projects: [{ tag: "intsem", name: "Interdisciplinary Seminar" }]

  function sec(m, d, hh, mm) { return new Date(2026, m - 1, d, hh || 23, mm === undefined ? 59 : mm).getTime() / 1000 }
  function deadline(id, status, due, extra) {
    var d = { id: id, status: status, due: due, link: "[[2026.10.09#^d" + id + "]]", doneAt: 0, grade: "", title: "d" + id, project: "" }
    for (var k in extra) d[k] = extra[k]
    return d
  }
  function task(title, extra) {
    var t = { title: title, text: title, anchor: 0, away: "", when: "", due: "", kind: "task", priority: 0, age: 0, project: "", path: [], key: "" }
    for (var k in extra) t[k] = extra[k]
    return t
  }
  // A row as one word: what the eye reads down the list.
  function said(rows) {
    return rows.map(function (r) {
      return r.kind === "head" || r.kind === "month" ? r.kind + ":" + r.text
        : r.kind === "band" ? "band:" + r.text + (r.open ? "" : " ▸") + " " + r.count
        : r.kind === "deadline" ? "d" + r.deadline.id
        : r.kind === "task" ? r.task.title
        : r.kind === "shelf" || r.kind === "grading" ? r.kind + ":" + r.count
        : r.kind + ":" + r.item.id
    })
  }
  function state(extra) {
    var s = { deadlines: [], tasks: [], projects: projects, raised: [], proposals: [], showShelf: false, showGrading: false, now: now }
    for (var k in extra) s[k] = extra[k]
    return s
  }

  function test_nothing_is_nothing() {
    compare(Next.rows(state({})), [])
  }

  function test_due_late_first_closed_today_after() {
    var rows = Next.rows(state({ deadlines: [
      deadline(1, "open", sec(10, 16)),
      deadline(2, "open", sec(10, 10)),                                   // late: leads
      deadline(3, "done", sec(10, 12), { doneAt: sec(10, 13, 8, 0) }),     // closed today: stays, after
      deadline(4, "done", sec(10, 11), { doneAt: sec(10, 12, 9, 0) }),     // closed before today: owed a grade
      deadline(5, "open", sec(10, 20), { link: "" }),                      // no line yet
      deadline(6, "open", sec(11, 2)),
      deadline(7, "cancelled", sec(10, 9), { doneAt: sec(10, 13, 7, 0) }),
    ] }))
    compare(said(rows), ["head:DUE", "month:" + Qt.formatDate(new Date(2026, 9, 10), "MMMM"), "d2", "d1",
                         "month:" + Qt.formatDate(new Date(2026, 10, 2), "MMMM"), "d6",
                         "month:" + Qt.formatDate(new Date(2026, 9, 10), "MMMM"), "d7", "d3",
                         "head:NOT IN A NOTE YET", "d5", "band:WAITING FOR A GRADE ▸ 1"])
  }

  function test_boxes_by_what_they_ask() {
    var rows = Next.rows(state({ tasks: [
      task("bound one", { anchor: 9 }),                                    // listed as its deadline, never here
      task("read ch 3", { due: "2026-10-20" }),
      task("outline", { when: "2026-10-14" }),
      task("low, new", { priority: 0, age: 1 }),
      task("high, older", { priority: 2, age: 3 }),
      task("high, new", { priority: 2, age: 1 }),
      task("a seminar thought", { kind: "bullet", project: "intsem" }),
      task("a bike thought", { kind: "bullet", project: "bikes", path: ["Bikes, the long list"] }),
      task("loose", { kind: "bullet" }),
      task("gone quiet", { away: "quiet" }),
    ] }))
    compare(said(rows), ["head:DOING", "month:" + Qt.formatDate(new Date(2026, 9, 14), "MMMM"), "outline", "read ch 3",
                         "head:TO SCHEDULE", "high, new", "high, older", "low, new",
                         "head:Interdisciplinary Seminar", "a seminar thought",
                         "head:Bikes, the long list", "a bike thought",   // a tag the list does not know: its heading's name
                         "head:No project", "loose",
                         "band:SET ASIDE ▸ 1"])
    var band = rows.filter(function (r) { return r.kind === "head" && r.text === "Interdisciplinary Seminar" })[0]
    compare(band.tag, "#intsem")
    compare(rows.filter(function (r) { return r.kind === "task" && r.task.title === "a seminar thought" })[0].under, "Interdisciplinary Seminar")
  }

  function test_folded_bands_unfold() {
    var s = state({ tasks: [task("gone quiet", { away: "quiet" })],
                    deadlines: [deadline(4, "done", sec(10, 11), { doneAt: sec(10, 12, 9, 0) }),
                                deadline(8, "done", sec(10, 10), { doneAt: sec(10, 11, 9, 0), grade: "1" })],
                    showShelf: true, showGrading: true })
    compare(said(Next.rows(s)), ["band:SET ASIDE 1", "gone quiet", "band:WAITING FOR A GRADE 1", "d4"])
    // Bands of their own, in every order: they fold again as they opened,
    // and folding every band leaves them be.
    var bands = Next.rows(s).filter(function (r) { return r.kind === "band" })
    compare(bands.map(function (r) { return [r.id, r.aside, r.next] }), [["shelf", true, null], ["grading", true, null]])
    compare(said(Next.rows(Object.assign({}, s, { order: "date", showShelf: false }))), ["band:SET ASIDE ▸ 1", "band:WAITING FOR A GRADE 1", "d4"])
  }

  // A box closed today, ticked or cancelled, stays until tomorrow after
  // the open ones; by day, one with no day is today's, not still "no day
  // yet" (2026-11-27).
  function test_boxes_closed_today_come_after() {
    var tasks = [task("ticked", { done: true, age: 1 }), task("to do", { age: 2 }), task("dropped", { cancelled: true, age: 3 }),
                 task("thought, ticked", { kind: "bullet", done: true }), task("thought", { kind: "bullet" }),
                 task("Tuesday, done", { when: "2026-10-14", done: true }), task("Tuesday", { when: "2026-10-14" })]
    compare(said(Next.rows(state({ tasks: tasks }))),
            ["head:DOING", "month:" + Qt.formatDate(new Date(2026, 9, 14), "MMMM"), "Tuesday", "Tuesday, done",
             "head:TO SCHEDULE", "to do", "ticked", "dropped",
             "head:No project", "thought", "thought, ticked"])
    var byDay = Next.rows(state({ tasks: tasks, order: "date", folds: { "*": true } }))
    var day = said(byDay)
    compare(day.slice(0, 2), ["band:TODAY 0", "band:DONE TODAY 4"])
    compare(day.slice(2, 6).sort(), ["Tuesday, done", "dropped", "thought, ticked", "ticked"])
    compare(day.slice(6), ["band:THIS WEEK 1", "Tuesday", "band:NO DAY YET 2", "to do", "thought"])
    var none = Next.rows(state({ tasks: tasks, order: "date" })).filter(function (r) { return r.id === "none" })[0]
    compare([none.count, none.next.title], [2, "to do"])
    // The strip counts what is open.
    compare(Next.courses(state({ tasks: tasks })).total, 3)
  }

  // A proposal away from its box says which box, and is not set in under
  // the row above it (2026-11-27: "drop it?" under "from the agent").
  function test_a_proposal_away_from_its_box_names_it() {
    var tasks = [task("outline", { when: "2026-10-14", key: "k1" }), task("someday", { key: "k2" })]
    var rows = Next.rows(state({ order: "date", tasks: tasks,
                                 proposals: [{ id: "p1", key: "k1", kind: "drop", title: "outline" },
                                             { id: "p2", key: "k2", kind: "drop", title: "someday" }] }))
    var p1 = rows.filter(function (r) { return r.item && r.item.id === "p1" })[0]
    var p2 = rows.filter(function (r) { return r.item && r.item.id === "p2" })[0]
    compare([p1.nested, p2.nested, p2.task.title], [true, false, "someday"])
    compare(Say.sayAsk(p2.item, p2.nested), "drop it? · someday")
  }

  // A course picked whose rows are all in folded bands opens them, as words
  // do; such a band says it is held open (2026-11-27).
  function test_a_course_picked_opens_what_holds_it() {
    var s = { tasks: [task("someday", { project: "thesis" }), task("today", { when: "2026-10-13" })], order: "date" }
    var rows = Next.rows(state(Object.assign({ lens: ["thesis"] }, s)))
    compare(said(rows), ["band:TODAY 0", "band:NO DAY YET 1", "someday"])
    compare(rows[1].forced, true)
    // Something of it showing already: the bands stay as they were.
    var more = Next.rows(state(Object.assign({ lens: ["thesis"] }, s, { tasks: s.tasks.concat([task("now", { project: "thesis", when: "2026-10-13" })]) })))
    compare(said(more), ["band:TODAY 1", "now", "band:NO DAY YET ▸ 1"])
    compare(more[0].forced, false)
    compare(said(Next.rows(state(Object.assign({ query: "#thesis" }, s)))), ["band:TODAY 0", "band:NO DAY YET 1", "someday"])
  }

  // The week starts where the calendar's does: on a Sunday start, Sunday
  // 18 October is next week's.
  function test_the_week_starts_where_the_calendar_s_does() {
    var d = [deadline(1, "open", sec(10, 17)), deadline(2, "open", sec(10, 18))]
    compare(said(Next.rows(state({ order: "date", deadlines: d, weekStart: 0 }))),
            ["band:TODAY 0", "band:THIS WEEK 1", "d1", "band:NEXT WEEK 1", "d2"])
    compare(said(Next.rows(state({ order: "date", deadlines: d }))), ["band:TODAY 0", "band:THIS WEEK 2", "d1", "d2"])
  }

  function test_proposals_where_the_box_is() {
    var tasks = [task("outline", { when: "2026-10-14", key: "k1" }), task("essay", { anchor: 6, key: "k6" })]
    var rows = Next.rows(state({
      tasks: tasks,
      deadlines: [deadline(6, "open", sec(10, 16))],
      raised: [{ id: "r1" }],
      proposals: [
        { id: "p1", key: "k1", kind: "do-date" },
        { id: "p2", key: "k6", kind: "priority", told: true },          // under the deadline its box is
        { id: "p3", key: "", kind: "question" },                        // about no box: from the agent
      ],
    }))
    compare(said(rows), ["head:DUE", "month:" + Qt.formatDate(new Date(2026, 9, 16), "MMMM"), "d6", "told:p2",
                         "head:DOING", "month:" + Qt.formatDate(new Date(2026, 9, 14), "MMMM"), "outline", "proposal:p1",
                         "head:FROM THE AGENT", "question:p3", "raised:r1"])
    compare(rows[3].task.key, "k6")
  }

  // A document to file goes in its course's band. Until 2026-10-30 the
  // band's "#intsem" was compared with the proposal's "intsem", and it
  // never did.
  function test_a_document_in_its_course_s_band() {
    var rows = Next.rows(state({
      tasks: [task("a seminar thought", { kind: "bullet", project: "intsem" })],
      proposals: [{ id: "f1", key: "", kind: "file", project: "intsem", name: "syllabus.pdf" },
                  { id: "f2", key: "", kind: "file", project: "bikes", name: "map.pdf" }],   // no band: from the agent
    }))
    compare(said(rows), ["head:Interdisciplinary Seminar", "proposal:f1", "a seminar thought",
                         "head:FROM THE AGENT", "proposal:f2"])
  }

  function test_tasks_by_anchor_and_key() {
    var tasks = [task("a", { anchor: 3, key: "ka" }), task("b", { key: "^tk1", keys: ["^tk1", "respro\told words"] })]
    compare(Next.taskOfAnchor(tasks, 3).title, "a")
    compare(Next.taskOfAnchor(tasks, 4), null)
    compare(Next.taskOfKey(tasks, "^tk1").title, "b")
    compare(Next.taskOfKey(tasks, "respro\told words").title, "b")
    compare(Next.taskOfKey(tasks, ""), null)
    // A proposal filed under a task's words-key before its card stamped ^tX stays attached to it.
    var rows = Next.rows(state({
      tasks: [task("essay outline", { key: "^tk1", keys: ["^tk1", "respro\tessay outline"], project: "respro", when: "2026-10-14" })],
      proposals: [{ id: "p9", key: "respro\tessay outline", kind: "priority", priority: 2 }],
    }))
    compare(said(rows), ["head:DOING", "month:" + Qt.formatDate(new Date(2026, 9, 14), "MMMM"), "essay outline", "proposal:p9"])
    compare(rows[3].task.key, "^tk1")
  }

  // The course strip (2026-11-03): a lens on the courses picked, words
  // typed into its ⌕, and two more orders.
  function strip_state(extra) {
    return state(Object.assign({
      tasks: [task("outline the talk", { project: "intsem", when: "2026-10-20", path: ["Talk"] }),
              task("read for the seminar", { project: "intsem" }),
              task("ask Bernd about scope", { project: "respro", path: ["Themenvorschlag"] }),
              task("call my sister"),
              task("gone quiet", { project: "respro", away: "quiet" }),
              task("essay", { anchor: 6, key: "k6", project: "respro" })],
      deadlines: [deadline(6, "open", sec(10, 16), { project: "respro", title: "essay" }),
                  deadline(7, "open", sec(11, 2), { project: "intsem", title: "review" })],
      proposals: [{ id: "p1", key: "k6", kind: "priority" }, { id: "p2", key: "", kind: "question", question: "when is the talk?" }],
      raised: [{ id: "r1", text: "the seminar is busy" }],
    }, extra))
  }

  function test_a_lens_keeps_its_courses_in_every_band() {
    var rows = Next.rows(strip_state({ lens: ["respro"] }))
    compare(said(rows), ["head:DUE", "month:" + Qt.formatDate(new Date(2026, 9, 16), "MMMM"), "d6", "proposal:p1",
                         "head:TO SCHEDULE", "ask Bernd about scope", "band:SET ASIDE ▸ 1"])
    // No project is a course of its own, and so is a question about no box.
    compare(said(Next.rows(strip_state({ lens: [""] }))), ["head:TO SCHEDULE", "call my sister", "head:FROM THE AGENT", "question:p2"])
    compare(said(Next.rows(strip_state({ lens: ["respro", "intsem"] }))).filter(function (x) { return x.charAt(0) === "d" }),
            ["d6", "d7"])
  }

  function test_words_and_tags_typed() {
    // Words are in the row's words, its section or its course's name:
    // "seminar" is the whole Interdisciplinary Seminar.
    compare(said(Next.rows(strip_state({ query: "seminar" }))),
            ["head:DUE", "month:" + Qt.formatDate(new Date(2026, 10, 2), "MMMM"), "d7",
             "head:DOING", "month:" + Qt.formatDate(new Date(2026, 9, 20), "MMMM"), "outline the talk",
             "head:TO SCHEDULE", "read for the seminar", "head:FROM THE AGENT", "raised:r1"])
    compare(said(Next.rows(strip_state({ query: "bernd scope" }))), ["head:TO SCHEDULE", "ask Bernd about scope"])
    compare(said(Next.rows(strip_state({ query: "talk" }))),
            ["head:DOING", "month:" + Qt.formatDate(new Date(2026, 9, 20), "MMMM"), "outline the talk",
             "head:FROM THE AGENT", "question:p2"])
    compare(said(Next.rows(strip_state({ query: "#int talk" }))),
            ["head:DOING", "month:" + Qt.formatDate(new Date(2026, 9, 20), "MMMM"), "outline the talk"])
    compare(said(Next.rows(strip_state({ query: "#nosuch" }))), [])
  }

  function test_by_course_and_by_date() {
    compare(said(Next.rows(strip_state({ order: "course" }))),
            ["head:Interdisciplinary Seminar", "month:DUE", "d7", "month:DOING", "outline the talk", "month:TO SCHEDULE", "read for the seminar",
             "head:Themenvorschlag", "month:DUE", "d6", "proposal:p1", "month:TO SCHEDULE", "ask Bernd about scope",
             "head:No project", "month:TO SCHEDULE", "call my sister",
             "band:SET ASIDE ▸ 1", "head:FROM THE AGENT", "question:p2", "raised:r1"])
    // By date, the bands narrow as they come near: today (nothing due,
    // said), this week, next week open; November and what has no day
    // yet folded, each with how much it holds.
    compare(said(Next.rows(strip_state({ order: "date" }))),
            ["band:TODAY 0", "band:THIS WEEK 1", "d6", "proposal:p1", "band:NEXT WEEK 1", "outline the talk",
             "band:" + Qt.formatDate(new Date(2026, 10, 2), "MMMM").toUpperCase() + " ▸ 1", "band:NO DAY YET ▸ 3",
             "band:SET ASIDE ▸ 1", "head:FROM THE AGENT", "question:p2", "raised:r1"])
  }

  // The date bands (2026-11-03), on Tuesday 13 October: late, today, the
  // rest of this week to Sunday, next week, the rest of October, then a
  // band a month.
  function date_state(extra) {
    return state(Object.assign({
      order: "date",
      deadlines: [deadline(1, "open", sec(10, 10)),                                   // late
                  deadline(2, "done", sec(10, 9), { doneAt: sec(10, 13, 8, 0) }),     // closed today: today's
                  deadline(3, "open", sec(10, 18)),                                   // Sunday: this week
                  deadline(4, "open", sec(10, 19)),                                   // Monday: next week
                  deadline(5, "open", sec(10, 26)),                                   // later in October
                  deadline(6, "open", sec(11, 2)),
                  deadline(7, "open", new Date(2027, 0, 15, 23, 59).getTime() / 1000)],
      tasks: [task("today's", { when: "2026-10-13" }), task("Sunday's too", { when: "2026-10-25" }), task("someday")],
    }, extra))
  }

  function test_date_bands_narrow_as_they_come_near() {
    var oct = Qt.formatDate(now, "MMMM").toUpperCase(), nov = Qt.formatDate(new Date(2026, 10, 2), "MMMM").toUpperCase()
    var jan = Qt.formatDate(new Date(2027, 0, 15), "MMMM yyyy").toUpperCase()
    compare(said(Next.rows(date_state({}))),
            ["band:LATE 1", "d1", "band:TODAY 1", "today's", "band:DONE TODAY ▸ 1", "band:THIS WEEK 1", "d3",
             "band:NEXT WEEK 2", "d4", "Sunday's too", "band:LATER IN " + oct + " ▸ 1",
             "band:" + nov + " ▸ 1", "band:" + jan + " ▸ 1", "band:NO DAY YET ▸ 1"])
    // A folded band says what comes first in it.
    var later = Next.rows(date_state({})).filter(function (r) { return r.kind === "band" && r.id === "rest" })[0]
    compare([later.next.title, later.next.ms], ["d5", sec(10, 26) * 1000])
  }

  // By day, a deadline goes on the day its line is to be worked on (⏳),
  // and on the day it is due only when its line has none (2026-11-15).
  function test_date_puts_a_deadline_on_its_lines_do_date() {
    var rows = Next.rows(state({
      order: "date", folds: { "*": true },
      deadlines: [deadline(1, "open", sec(11, 2)), deadline(2, "open", sec(10, 15)), deadline(3, "done", sec(11, 2), { doneAt: sec(10, 13, 8, 0) })],
      tasks: [task("essay", { anchor: 1, when: "2026-10-14" }), task("talk", { anchor: 2 }),
              task("report", { anchor: 3, when: "2026-10-20" })] }))
    // d1 is due in November but worked on tomorrow: this week, before d2,
    // which has no do-date and is due on Thursday. A closed one is past
    // working on: its do-date no longer places it, nor its due day — it
    // was done today.
    compare(said(rows), ["band:TODAY 0", "band:DONE TODAY 1", "d3", "band:THIS WEEK 2", "d1", "d2"])
    var week = rows.filter(function (r) { return r.kind === "band" && r.id === "week" })[0]
    compare([week.next.title, week.next.ms], ["d1", new Date(2026, 9, 14).getTime()])
  }

  // What was closed today waits folded after TODAY (2026-11-18, the UX
  // evaluation's F4), saying no "next"; a band of rows with no day says
  // no day either (it said "Thu 1 Jan", the epoch).
  function test_date_closed_today_folds_after_today() {
    var rows = Next.rows(date_state({}))
    var done = rows.filter(function (r) { return r.kind === "band" && r.id === "done" })[0]
    compare([done.open, done.count, done.next], [false, 1, null])
    var bands = rows.filter(function (r) { return r.kind === "band" }).map(function (r) { return r.id })
    compare(bands.indexOf("done"), bands.indexOf("today") + 1)
    var none = rows.filter(function (r) { return r.kind === "band" && r.id === "none" })[0]
    compare([none.next.title, none.next.ms], ["someday", 0])
    compare(said(Next.rows(date_state({ folds: { done: true } }))).indexOf("d2") >= 0, true)
    compare([Say.sayDue("2026-10-13", now), Say.sayDue("2026-10-16", now), Say.sayDue("2026-10-10", now)],
            ["due today", "due " + Qt.formatDate(new Date(2026, 9, 16), "ddd d MMM"), "3 days late"])
  }

  function test_date_bands_fold_and_unfold() {
    function bandsSaid(folds) {
      return said(Next.rows(date_state({ folds: folds }))).filter(function (x) { return x.indexOf("band:") === 0 })
    }
    // Unfold all, then fold one: the one wins. What is late never folds.
    var all = bandsSaid({ "*": true, week: false })
    compare(all.filter(function (x) { return x.indexOf("▸") >= 0 }), ["band:THIS WEEK ▸ 1"])
    var none = bandsSaid({ "*": false })
    compare(none.filter(function (x) { return x.indexOf("▸") < 0 }), ["band:LATE 1"])
    compare(said(Next.rows(date_state({ folds: { "*": false, "m2026-11": true } }))).indexOf("d6") >= 0, true)
    // Words typed are looked for everywhere: every band open.
    compare(said(Next.rows(date_state({ folds: { "*": false }, query: "d" }))).filter(function (x) { return x.indexOf("▸") >= 0 }), [])
  }

  function test_date_bands_at_the_turn_of_a_month_and_on_a_sunday() {
    // Thursday 26 November: next week runs into December, so there is no
    // rest of November, and December starts after next week.
    var thu = new Date(2026, 10, 26, 9, 0)
    var rows = Next.rows(state({ now: thu, order: "date", folds: { "*": true },
                                 deadlines: [deadline(1, "open", sec(11, 28)), deadline(2, "open", sec(12, 3)), deadline(3, "open", sec(12, 10))] }))
    compare(said(rows), ["band:TODAY 0", "band:THIS WEEK 1", "d1", "band:NEXT WEEK 1", "d2",
                         "band:" + Qt.formatDate(new Date(2026, 11, 10), "MMMM").toUpperCase() + " 1", "d3"])
    // On a Sunday this week is over: Monday is next week's.
    var sun = new Date(2026, 9, 18, 9, 0)
    compare(said(Next.rows(state({ now: sun, order: "date", deadlines: [deadline(1, "open", sec(10, 19))] }))),
            ["band:TODAY 0", "band:NEXT WEEK 1", "d1"])
  }

  function test_the_strip_s_chips() {
    var c = Next.courses(strip_state({ lens: ["respro"] }))
    compare(c.chips.map(function (x) { return x.label + " " + x.count }), ["intsem 3", "respro 2", "none 1"])
    var respro = c.chips[1]
    compare([respro.due, respro.doing, respro.later, respro.next.title], [1, 0, 1, "essay"])
    compare([c.shown, c.total, c.outside], [2, 6, 1])
    // Words change the counts, not the chips; a #tag typed is a lens, not a count.
    var w = Next.courses(strip_state({ query: "#res seminar" }))
    compare(w.chips.map(function (x) { return x.label + " " + x.count }), ["intsem 3", "respro 0", "none 0"])
    compare(w.shown, 0)
  }

  // A band for a tag the curriculum does not name takes its heading from a
  // box under its own course — never from one written inside another's.
  // The week (2026-12-01): a band a day for seven days, today first, with
  // what is late and what was closed today in it; each row on its do-date,
  // else its due day; then what has no day, and what is past the week. In
  // the week a run of empty days is one band; on the board each day keeps
  // its own, a column each.
  function weekState(order) {
    return state({
      order: order,
      deadlines: [deadline(1, "open", sec(11, 2)), deadline(2, "open", sec(10, 15)),
                  deadline(3, "done", sec(10, 12), { doneAt: sec(10, 13, 8, 0) }),
                  deadline(4, "open", sec(10, 11)), deadline(5, "open", sec(10, 30))],
      tasks: [task("essay", { anchor: 1, when: "2026-10-14" }), task("talk", { anchor: 2 }),
              task("plan", { when: "2026-10-16" }), task("loose")] })
  }
  function test_the_week_a_band_a_day() {
    var rows = Next.rows(weekState("week"))
    compare(said(rows), ["band:Tuesday 13  ·  today 2", "d4", "d3", "band:Wednesday 14 1", "d1",
                         "band:Thursday 15 1", "d2", "band:Friday 16 1", "plan",
                         "band:Sat 17  ·  Sun 18  ·  Mon 19 0", "band:Unplanned 1", "loose", "band:After Mon 19 1", "d5"])
    var bands = rows.filter(function (r) { return r.kind === "band" })
    compare(bands.map(function (b) { return !!b.day && b.open }), [true, true, true, true, true, true, true])
    compare([bands[0].today, bands[0].ms], [true, new Date(2026, 9, 13).getTime()])
    compare(bands[4].free, true)
  }
  function test_the_board_a_column_a_day() {
    var rows = Next.rows(weekState("board"))
    compare(said(rows).filter(function (w) { return w.indexOf("band:") === 0 }),
            ["band:Tuesday 13  ·  today 2", "band:Wednesday 14 1", "band:Thursday 15 1", "band:Friday 16 1",
             "band:Saturday 17 0", "band:Sunday 18 0", "band:Monday 19 0", "band:Unplanned 1", "band:After Mon 19 1"])
  }

  // 2026-12-02: the boxes of one day, or of none, in the order they were
  // written. Qt's sort does not keep ties as they came, so a day's boxes
  // changed places at every save (the ÖH list, a box accepted at a time).
  function test_a_day_keeps_the_order_they_were_written_in() {
    var names = ["cantine", "staff party", "jäger", "santa", "punch", "beer", "karaoke", "beerpong",
                 "cups", "balls", "catering", "music", "decoration", "photos", "printer"]
    var tasks = names.map(function (n) { return task(n, { when: "2026-10-13" }) })
      .concat(names.map(function (n) { return task("later " + n) }))
    var rows = said(Next.rows(state({ order: "board", tasks: tasks })))
    var today = rows.slice(1, 1 + names.length)
    compare(today, names)
    var none = rows.indexOf("band:Unplanned " + names.length)
    verify(none > 0)
    compare(rows.slice(none + 1, none + 1 + names.length), names.map(function (n) { return "later " + n }))
  }

  // 2026-12-10 (Pedro's pick A): a card put somewhere in a day by hand
  // stays there, in the week and on the board, and in Unplanned; one that
  // came since goes after the placed ones; After keeps its dates; a key
  // is a box's day and words, or a deadline's number.
  function test_a_day_keeps_the_order_cards_were_put_in() {
    var tasks = [task("a", { date: "2026-10-12", when: "2026-10-14" }), task("b", { date: "2026-10-12", when: "2026-10-14" }),
                 task("c", { date: "2026-10-12", when: "2026-10-14" }), task("new", { date: "2026-10-13", when: "2026-10-14" }),
                 task("x", { date: "2026-10-12" }), task("y", { date: "2026-10-12" })]
    var deadlines = [deadline(7, "open", sec(10, 14, 17, 0))]
    var key = function (t) { return Next.keyOf({ kind: "task", task: t }) }
    compare(key(tasks[0]), "t2026-10-12|a")
    compare(Next.keyOf({ kind: "deadline", deadline: deadlines[0] }), "d7")
    var order = { "2026-10-14": ["t2026-10-12|c", "d7", "t2026-10-12|a", "t2026-10-12|b"], none: ["t2026-10-12|y"] }
    ;["board", "week"].forEach(function (o) {
      var rows = said(Next.rows(state({ order: o, tasks: tasks, deadlines: deadlines, dayOrder: order })))
      var wed = rows.indexOf("band:Wednesday 14 5")
      verify(wed > 0, o + ": " + rows)
      compare(rows.slice(wed + 1, wed + 6), ["c", "d7", "a", "b", "new"], o)
      var none = rows.indexOf("band:Unplanned 2")
      compare(rows.slice(none + 1, none + 3), ["y", "x"], o)
    })
    // With nothing placed, as before: by the day, then as written.
    var plain = said(Next.rows(state({ order: "board", tasks: tasks, deadlines: deadlines })))
    var w = plain.indexOf("band:Wednesday 14 5")
    compare(plain.slice(w + 1, w + 6), ["a", "b", "c", "new", "d7"])
  }

  function test_a_band_named_by_its_own_heading() {
    var stray = task("confirm the scope", { project: "thesis", claimed: "dtm", path: ["Speculative Environments"] })
    var own = task("read Martin's thesis", { project: "thesis", claimed: "thesis", path: ["Master Thesis"] })
    compare(Next.bandName("thesis", [stray, own], projects), "Master Thesis")
    compare(Next.bandName("thesis", [stray], projects), "thesis")
    compare(Next.bandName("intsem", [stray], projects), "Interdisciplinary Seminar")
  }

  // An archived project's undated boxes leave the dashboard; its dated
  // ones and its deadlines stay (2026-12-06).
  function test_archived_undated_boxes_leave() {
    var tasks = [task("old note", { project: "msc1", kind: "note" }), task("old to schedule", { project: "msc1", priority: 2 }),
                 task("old with a day", { project: "msc1", when: "2026-10-20" }), task("bound", { project: "msc1", anchor: 7 }),
                 task("current", { project: "intsem", kind: "note" })]
    var kept = Next.leaveArchived(tasks, { msc1: true })
    compare(kept.map(function (t) { return t.title }), ["old with a day", "bound", "current"])
    compare(Next.leaveArchived(tasks, {}).length, 5)
    var rows = said(Next.rows(state({ tasks: kept })))
    verify(rows.indexOf("old note") < 0 && rows.indexOf("old with a day") >= 0)
  }
}
