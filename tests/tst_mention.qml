import QtQuick
import QtTest
import "../plugin-page/Mention.js" as Mention

// `@`'s one list (Mention.js, 2026-12-06): projects, papers and notes
// ranked by how well they match, then by what this note and this moment
// point at.
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_mention.qml
Item {
  TestCase {
    name: "Mention"

    readonly property var now: 1800000000000
    function paper(key, label, title, projects) {
      return Mention.paper({ key: key, aliases: [], label: label, authors: label.replace(/ \d+$/, ""), year: label.replace(/^.* /, ""), title: title, projects: projects || [] })
    }
    function cands() {
      return [
        Mention.project({ tag: "geront", name: "Gerontology seminar", archived: "2026-01-01" }),
        Mention.project({ tag: "adaptable", name: "Adaptable Design" }),
        paper("gero1996design", "Gero 1996", "Design prototypes", ["Adaptable Design", "adaptable"]),
        paper("gero2002theory", "Gero 2002", "Towards a theory of designing as situated acts"),
        paper("gerokannengiesser2004situated", "Gero and Kannengiesser 2004", "The situated function-behaviour-structure framework", ["adaptable"]),
        paper("dorst2011core", "Dorst 2011", "The core of design thinking", ["adaptable"]),
        Mention.note("Gero reading notes.md"),
        Mention.note("meetings/Gerhard meeting.md"),
        Mention.note("adaptable/Method chapter notes.md")
      ]
    }
    function ids(rs) { return rs.map(function (r) { return r.item.id }) }

    function test_quality() {
      compare(Mention.quality("gero", ["gero1996design"], []), 0, "a key's start")
      compare(Mention.quality("prot", ["gero1996design"], ["gero 1996 design prototypes"]), 1, "a title word's start")
      compare(Mention.quality("1996", ["gero1996design"], []), 2, "inside a key")
      compare(Mention.quality("gero96", ["gero1996design"], []), 3, "letters in order")
      compare(Mention.quality("ge", ["dorst2011core"], []), -1)
      compare(Mention.quality("xyz", ["gero1996design"], []), -1)
    }

    function test_match_first_then_context() {
      var r = Mention.rank(cands(), "ger", { here: {}, tags: [], used: {}, now: now }, 8)
      // Plain match: names starting "ger", shortest first; the archived project last.
      compare(ids(r)[r.length - 1], "#geront")
      verify(ids(r).indexOf("@dorst2011core") < 0)
    }

    function test_cited_above_comes_first() {
      var r = Mention.rank(cands(), "ger", { here: { "@gero2002theory": true }, tags: [], used: {}, now: now }, 8)
      compare(r[0].item.id, "@gero2002theory")
      compare(r[0].why, "cited above")
    }

    function test_the_notes_projects_lift_their_papers() {
      var r = Mention.rank(cands(), "ger", { here: {}, tags: ["adaptable"], used: {}, now: now }, 8)
      compare(r[0].item.id, "@gero1996design")
      compare(r[0].why, "in #adaptable")
    }

    function test_used_lately_lifts_and_fades() {
      var fresh = Mention.rank(cands(), "ger", { here: {}, tags: [], used: { "meetings/Gerhard meeting.md": now - 3600000 }, now: now }, 8)
      compare(fresh[0].item.id, "meetings/Gerhard meeting.md")
      compare(fresh[0].why, "used 1h ago")
      var old = Mention.rank(cands(), "ger", { here: {}, tags: [], used: { "meetings/Gerhard meeting.md": now - 30 * 86400000 }, now: now }, 8)
      verify(old[0].item.id !== "meetings/Gerhard meeting.md")
      compare(old.filter(function (x) { return x.item.id === "meetings/Gerhard meeting.md" })[0].why, "")
    }

    function test_a_good_match_beats_weak_context() {
      // A note linked above but only matching letters-in-order loses to a
      // name that starts with what was typed.
      var r = Mention.rank(cands(), "gero96", { here: {}, tags: [], used: {}, now: now }, 8)
      compare(r[0].item.id, "@gero1996design")
    }

    function test_letters_in_order_only_when_nothing_matches_better() {
      // `@moser` once offered "Motivation Letter…" and
      // "non-microsoft-benchmark" beside the paper (Pedro, 2026-12-06).
      var cs = [paper("moser2023individual", "Moser et al. 2023", "An individual-oriented algorithm"),
                Mention.note("human/Career/Motivation Letter ECS Summer School.md"),
                Mention.note("archive/non-microsoft-benchmark.md")]
      compare(ids(Mention.rank(cs, "moser", { here: {}, tags: [], used: {}, now: now }, 8)), ["@moser2023individual"])
      compare(ids(Mention.rank(cs.slice(1), "moser", { here: {}, tags: [], used: {}, now: now }, 8)).length, 2,
              "…and still found when nothing better is")
    }

    function test_each_word_typed_matches_on_its_own() {
      // "moser 2026" as one string matched nothing but letters in order;
      // each word now matches on its own, the paper whose name starts with
      // the first word above a note that merely holds both (2026-12-06).
      var cs = [paper("moser2023individual", "Moser et al. 2023", "An individual-oriented algorithm"),
                paper("moser2026identifying", "Moser et al. 2026", "Identifying environmental stress factors"),
                Mention.note("projects/thesis_itu/meetings/2026-10-28_moser.md")]
      compare(ids(Mention.rank(cs, "moser 2026", { here: {}, tags: [], used: {}, now: now }, 8)),
              ["@moser2026identifying", "projects/thesis_itu/meetings/2026-10-28_moser.md"])
      compare(ids(Mention.rank(cs, "moser et al", { here: {}, tags: [], used: {}, now: now }, 8)).slice(0, 2),
              ["@moser2023individual", "@moser2026identifying"], "…a paper found by how it is cited")
    }

    function test_nothing_typed_offers_only_what_the_moment_points_at() {
      var r = Mention.rank(cands(), "", { here: { "@gero1996design": true, "#adaptable": true }, tags: ["adaptable"], used: {}, now: now }, 8)
      var got = ids(r)
      verify(got.indexOf("@gero1996design") >= 0)
      verify(got.indexOf("#adaptable") >= 0)
      verify(got.indexOf("@dorst2011core") >= 0, "in #adaptable")
      verify(got.indexOf("adaptable/Method chapter notes.md") >= 0, "a note in the project's folder")
      verify(got.indexOf("@gero2002theory") < 0, "nothing points at it")
      verify(got.indexOf("#geront") < 0)
      compare(r[0].why === "cited above" || r[0].why === "this note's project", true)
    }

    function test_nothing_typed_leaves_projects_to_the_sidebars_order() {
      // A project only reached lately is not lifted with nothing typed: the
      // page lists the projects after, as the sidebar orders them.
      var r = Mention.rank(cands(), "", { here: {}, tags: [], used: { "#adaptable": now - 60000 }, now: now }, 8)
      compare(r.length, 0)
      var typed = Mention.rank(cands(), "a", { here: {}, tags: [], used: { "#adaptable": now - 60000 }, now: now }, 8)
      compare(typed[0].item.id, "#adaptable")
      compare(typed[0].why, "reached just now")
    }

    function test_accents_and_case_aside() {
      var c = [Mention.note("Über Entwurf.md")]
      compare(Mention.rank(c, "uber", { now: now }, 8).length, 1)
      compare(Mention.rank(c, "ÜBER", { now: now }, 8).length, 1)
    }

    // What the note's box reads as called (2026-12-09): `@` takes accents
    // and up to four words, `#` one word, never mid-word.
    function test_what_is_being_called() {
      compare(Mention.typed("see @müller").query, "müller")
      compare(Mention.typed("see @moser 2026").query, "moser 2026")
      compare(Mention.typed("see @moser 2026").several, true)
      compare(Mention.typed("@gero").lead, "")
      compare(Mention.typed("@gero").several, false)
      compare(Mention.typed("@a b c d e"), null, "five words is a sentence")
      compare(Mention.typed("mail a@b"), null, "an address is no call")
      compare(Mention.typed("#thesis").sign, "#")
      compare(Mention.typed("#the sis"), null, "a tag is one word")
      compare(Mention.typed("@gero1996."), null, "a full stop ends it")
      var both = Mention.typed("@moser #th")
      compare(both.sign, "#")
      compare(both.query, "th")
      // Ranked as typed, each word folded: the box has something to show.
      var c = [paper("moser2026identifying", "Moser et al. 2026", "Identifying design moves")]
      compare(Mention.rank(c, Mention.typed("@moser 2026").query, { now: now }, 8).length, 1)
    }

    function test_ago() {
      compare(Mention.ago(30000), "just now")
      compare(Mention.ago(5 * 60000), "5 min ago")
      compare(Mention.ago(2 * 3600000), "2h ago")
      compare(Mention.ago(30 * 3600000), "yesterday")
      compare(Mention.ago(3 * 86400000), "3 days ago")
    }
  }
}
