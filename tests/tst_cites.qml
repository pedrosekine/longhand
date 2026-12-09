import QtQuick
import QtTest
import "../plugin-page/Cites.js" as Cites
import "../plugin-page/Emph.js" as Emph

// Citations: Pandoc's [@key], read in a line, drawn letter for letter,
// read back as written, and offered while a key is being typed.
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_cites.qml
Item {
  TestCase {
    name: "Cites"

    function test_citations_in_a_line() {
      var s = "adapted [@eckert2003can, p. 3]. Gero [see @gero1996design; -@dorst2011core] too"
      var c = Cites.inLine(s)
      compare(c.length, 2)
      compare(s.substring(c[0].at, c[0].end), "[@eckert2003can, p. 3]")
      compare(c[0].keys.length, 1)
      compare(c[0].keys[0].key, "eckert2003can")
      compare(s.substring(c[0].keys[0].mark, c[0].keys[0].end), "@eckert2003can")
      compare(c[1].keys.map(function (k) { return k.key }).join(","), "gero1996design,dorst2011core")
      compare(s.substring(c[1].keys[1].mark, c[1].keys[1].at), "-@", "the year-only form's dash is part of the mark")
      compare(Cites.inLine("[@smith04.]")[0].keys[0].key, "smith04", "a key never ends in punctuation")
      compare(Cites.inLine("[@doe:2020/x]")[0].keys[0].key, "doe:2020/x", "inside, Pandoc's punctuation is the key's")
      // As the export reads them (agent/cites.py, 2026-12-09).
      compare(Cites.inLine("[@müller2020, p. 3]")[0].keys[0].key, "müller2020", "any script's letters")
      compare(Cites.inLine("[@Иванов2019; @東京2020]")[0].keys.map(function (k) { return k.key }).join(), "Иванов2019,東京2020")
      compare(Cites.inLine("[@key--and]")[0].keys[0].key, "key", "never two marks together")
      compare(Cites.inLine("[mail müller@b.org]").length, 0, "an address after any letter is no key")
      Cites.knowKeys(function () { return true })
      try {
        compare(Cites.inLine("as @müller2020 says")[0].keys[0].key, "müller2020", "in the text too")
        compare(Cites.inLine("as @key--and")[0].keys[0].key, "key")
        compare(Cites.inLine("[Read @gero1996](https://x.org)").length, 0, "a link's words are the link's, as the export reads them")
        compare(Cites.inLine("![a @gero1996 plot](p.png)").length, 0, "and an image's")
        compare(Cites.inLine("[Read](x.md) @gero1996").length, 1, "a key after a link is one")
      } finally {
        Cites.knowKeys(null)
      }
    }

    function test_what_is_not_a_citation() {
      compare(Cites.inLine("mail me at a@b.org").length, 0, "a bare @ is never one")
      compare(Cites.inLine("write @gero1996design").length, 0, "nor a bare key: @ calls a project")
      compare(Cites.inLine("[[@note]]").length, 0, "a wikilink is a file")
      compare(Cites.inLine("[@x](https://x.org)").length, 0, "a markdown link's text is a link")
      compare(Cites.inLine("![@x](a.png)").length, 0, "an image's text is an image's")
      compare(Cites.inLine("[mail a@b.org]").length, 0, "an address in brackets is not one")
      compare(Cites.inLine("[ ]").length, 0)
    }

    function test_drawn_letter_for_letter() {
      var s = "the task [@eckert2003can, p. 3] and [[Notes]]."
      var ls = Emph.linksIn(s)
      compare(ls.length, 2, "a link and a citation, in order")
      compare(ls[0].kind, "cite")
      compare(ls[1].kind, "wiki")
      verify(Emph.has(s))
      verify(Emph.swaps(s))
      verify(!Emph.swaps("[[Notes]] only"))
      var known = { eckert2003can: true }
      var html = Emph.html(s, "mono", { color: "#00f", missing: "#999", source: "#555", reveal: -1, cite: "#a52",
                                        known: function () { return true }, citeKnown: function (k) { return !!known[k] } })
      verify(html.indexOf("color:#a52\">(") >= 0, "the bracket drawn round, in the citation colour")
      verify(html.indexOf(", p. 3)</span>") >= 0, "…and closed round")
      verify(html.indexOf("@</span>") >= 0, "the @ drawn to nothing")
      var missing = Emph.html("[@nobody2020]", "mono", { color: "#00f", missing: "#999", source: "#555", reveal: -1, cite: "#a52",
                                                         known: function () { return true }, citeKnown: function () { return false } })
      verify(missing.indexOf("color:#999\">nobody2020") >= 0, "a key no paper has, faint")
      var shown = Emph.html(s, "mono", { color: "#00f", missing: "#999", source: "#555", reveal: 9, cite: "#a52",
                                         known: function () { return true }, citeKnown: function () { return true } })
      verify(shown.indexOf("[@eckert2003can, p. 3]") >= 0, "with the cursor in it, as written")
      compare(Emph.linksIn("`[@code]` here").length, 0, "in code it is code")
    }

    function test_read_back() {
      var body = "see [@gero1996design] here"
      var drawn = "see (@gero1996design) here"
      compare(Emph.readBack(drawn, drawn, body), body, "nothing typed: the body")
      compare(Emph.readBack(drawn, "see (@gero1996design) here!", body), body + "!", "typed after")
      compare(Emph.readBack(drawn, "So see (@gero1996design) here", body), "So " + body, "typed before")
      compare(Emph.readBack(drawn, "see (@gero1996design) (x) here", body), "see [@gero1996design] (x) here",
              "a round bracket typed stays round, the drawn ones go back square")
      compare(Emph.readBack(drawn, "see (@gero1996design)here", body), "see [@gero1996design]here", "a letter deleted")
    }

    function test_the_key_being_written() {
      var q = Cites.queryAt("adapted [@ger", 13)
      compare(q.mark, 9)
      compare(q.query, "ger")
      compare(q.closed, false)
      q = Cites.queryAt("x [@a; @do] y", 10)
      compare(q.query, "do")
      compare(q.closed, true)
      q = Cites.queryAt("x [@gero1996design, p. 3]", 6)
      compare(q.query, "ge")
      compare(q.end, 18, "the key under the cursor runs on past it")
      compare(Cites.queryAt("[@", 2).query, "")
      compare(Cites.queryAt("[-@g", 4).query, "g")
      compare(Cites.queryAt("mail a@b", 8), null, "no bracket, no citation")
      compare(Cites.queryAt("[x] @g", 6), null, "a closed bracket")
      compare(Cites.queryAt("[[@g", 4), null, "a wikilink being written")
      compare(Cites.queryAt("[mail a@b", 9), null, "an address")
    }

    function test_papers_for_a_query() {
      var papers = [
        { key: "gero1996design", aliases: [], label: "Gero 1996", title: "Design prototypes", year: "1996", projects: [] },
        { key: "gero2004situated", aliases: ["gero2004the"], label: "Gero and Kannengiesser 2004", title: "The situated FBS framework", year: "2004", projects: ["adaptable"] },
        { key: "dorst2011core", aliases: [], label: "Dorst 2011", title: "The core of design thinking", year: "2011", projects: ["adaptable"] }
      ]
      var m = Cites.match(papers, "ger", ["adaptable"])
      compare(m.length, 2)
      compare(m[0].paper.key, "gero2004situated", "the note's project first")
      verify(m[0].mine)
      compare(Cites.match(papers, "core design", []).map(function (x) { return x.paper.key }).join(), "dorst2011core", "every word, the title's too")
      compare(Cites.match(papers, "1996", []).length, 1)
      compare(Cites.match(papers, "", ["adaptable"]).length, 3)
      compare(Cites.match(papers, "gero2004the", [])[0].paper.key, "gero2004situated", "an old key finds its paper")
      var idx = Cites.index(papers)
      compare(idx.gero2004the.key, "gero2004situated")
      compare(idx.dorst2011core.label, "Dorst 2011")
    }

    function test_as_it_will_print() {
      var papers = { eckert2003can: { label: "Eckert and Clarkson 2003", year: "2003" }, gero1996design: { label: "Gero 1996", year: "1996" } }
      var of = function (k) { return papers[k] || null }
      var s = "x [@eckert2003can, p. 3] [see @gero1996design; -@eckert2003can] [@nobody]"
      var c = Cites.inLine(s)
      compare(Cites.shownText(Cites.shown(s, c[0], of)), "(Eckert and Clarkson 2003, p. 3)")
      compare(Cites.shownText(Cites.shown(s, c[1], of)), "(see Gero 1996; 2003)", "words kept, the year alone for -@")
      var missing = Cites.shown(s, c[2], of)
      compare(Cites.shownText(missing), "(nobody)", "a key no paper has, as written")
      verify(missing[1].faint)
      var html = Emph.html(s, "mono", { color: "#00f", missing: "#999", source: "#555", reveal: -1, cite: "#a52",
                                        known: function () { return true }, citeKnown: function () { return true },
                                        citeWidth: function (l) { return 120.5 }, citeClose: function (c) { return 4.25 } })
      verify(html.indexOf("<span style=\"color:transparent;letter-spacing:120.5px\">[</span>") >= 0, "the first letter, at the line's size, holds the room for what is drawn over it")
      verify(html.indexOf("<span style=\"color:transparent;letter-spacing:-4.25px\">]</span>") >= 0, "the last, at the line's size, takes back its own width (the line's height, the cursor's)")
      verify(html.indexOf("(Eckert") < 0, "the reading itself is the editor's, over the line")
    }

    function test_in_the_text() {
      // 2026-12-09: a bare @key the library knows is Pandoc's narrative
      // citation, "Gero (1996)", its page in brackets after it.
      var papers = { gero1996design: { label: "Gero 1996", authors: "Gero", year: "1996" },
                     eckert2003can: { label: "Eckert and Clarkson 2003", authors: "Eckert and Clarkson", year: "2003" } }
      var of = function (k) { return papers[k] || null }
      Cites.knowKeys(function (k) { return !!papers[k] })
      try {
        var s = "As @gero1996design argues, and @eckert2003can [p. 3] shows; mail a@gero1996design or @someone. [@gero1996design]"
        var c = Cites.inLine(s)
        compare(c.length, 3, "two in the text, one in brackets; an address and an unknown handle are words")
        verify(c[0].narrative)
        compare(s.substring(c[0].at, c[0].end), "@gero1996design")
        compare(Cites.shownText(Cites.shown(s, c[0], of)), "Gero (1996)")
        compare(s.substring(c[1].at, c[1].end), "@eckert2003can [p. 3]", "its page, in brackets right after it, is the citation's")
        compare(Cites.shownText(Cites.shown(s, c[1], of)), "Eckert and Clarkson (2003, p. 3)")
        compare(Cites.pageOf(s, c[1], c[1].keys[0]), 3)
        verify(!c[2].narrative, "a key in brackets is the bracketed form")
        compare(Cites.inLine("@gero1996design.")[0].keys[0].key, "gero1996design", "the sentence's full stop is not the key's")
        compare(Cites.inLine("`@gero1996design`").length, 1, "read here; code is Emph's to leave out")
        compare(Emph.linksIn("`@gero1996design` x").length, 0, "in code it is code")
        // Drawn: the @ to nothing, the key in the citation colour; one piece to the cursor.
        verify(Emph.has("As @gero1996design argues"))
        var html = Emph.html("As @gero1996design argues", "mono", { color: "#00f", missing: "#999", source: "#555", reveal: -1, cite: "#a52",
                                                                   known: function () { return true }, citeKnown: function () { return true } })
        verify(html.indexOf("@</span><span style=\"color:#a52\">gero1996design</span>") >= 0, html)
        compare(Emph.stops("As @gero1996design argues").filter(function (x) { return x.arrow }).length, 1, "one piece to the arrows")
      } finally {
        Cites.knowKeys(null)
      }
      compare(Cites.inLine("As @gero1996design argues").length, 0, "until the library is read, no bare key is one")
      // What Emph keeps of a line is read again when the keys change.
      compare(Emph.linksIn("As @gero1996design argues").length, 0)
      Cites.knowKeys(function (k) { return k === "gero1996design" })
      compare(Emph.linksIn("As @gero1996design argues").length, 1, "the library read: a citation")
      Cites.knowKeys(null)
      compare(Emph.linksIn("As @gero1996design argues").length, 0, "and gone with it")
    }

    function test_the_page_it_names() {
      var s = "[@a, p. 12; @b, pp. 3-4] [@c]"
      var c = Cites.inLine(s)
      compare(Cites.pageOf(s, c[0], c[0].keys[0]), 12)
      compare(Cites.pageOf(s, c[0], c[0].keys[1]), 3)
      compare(Cites.pageOf(s, c[1], c[1].keys[0]), 0)
      compare(Cites.keyAt(c[0], 13).key, "b")
      compare(Cites.keyAt(c[0], 0).key, "a")
    }
  }
}
