import QtQuick
import QtTest
import "../plugin-page/Links.js" as Links
import "../plugin-page/Rows.js" as Rows

// Links: what a note points at, and where it is, by Obsidian's rules.
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_links.qml
Item {
  TestCase {
    name: "Links"

    function test_an_image_line() {
      compare(Links.imageLine("![[Pasted image 2022.png]]").target, "Pasted image 2022.png")
      compare(Links.imageLine("![[shot.png|300]]").width, 300)
      compare(Links.imageLine("![[shot.png|300x200]]").width, 300)
      compare(Links.imageLine("![[shot.png|a caption]]").alt, "a caption")
      var md = Links.imageLine("![a cat](2022-01-01.assets/cat%20one.png)")
      compare(md.target, "2022-01-01.assets/cat one.png", "a markdown path is decoded")
      compare(md.alt, "a cat")
      compare(md.wiki, false)
      compare(Links.imageLine("![x|250](a.jpg)").width, 250)
      compare(Links.imageLine("![[A note]]"), null, "an embedded note is not an image")
      compare(Links.imageLine("text ![[a.png]]"), null, "only a line that is the image")
      compare(Links.imageLine("![](https://example.org/a.png)"), null, "nothing fetched from the web")
    }

    // The note beside, to read (2026-12-09, the review): no front matter,
    // links and citations drawn as links the page follows, no ^ids, code
    // as written.
    function test_readable_beside() {
      var note = ["---", "tags: [x]", "---", "# Plan ^top",
                  "See [[Session 1|the first]], [[Notes#Themes]] and [[#Top]].",
                  "As [@gero1996] says, and [web](https://x.org) or [other](sub/b%20c.md#Part).",
                  "> [!note] Mind this", "> [!tip]", "![[shot.png]]",
                  "`[[not a link]]` stays", "```", "[[in code]] ^id", "```"].join("\n")
      var cites = function (l) {
        var i = l.indexOf("[@gero1996]")
        return i < 0 ? [] : [{ at: i, end: i + 11, key: "gero1996", text: "(Gero 1996)" }]
      }
      var r = Links.readable(note, cites).split("\n")
      compare(r[0], "# Plan", "front matter and the block id gone")
      compare(r[1], "See [the first](wiki:Session%201), [Notes › Themes](wiki:Notes%23Themes) and [Top](wiki:%23Top).")
      compare(r[2], "As [(Gero 1996)](cite:gero1996) says, and [web](https://x.org) or [other](md:sub%2Fb%20c.md%23Part).")
      compare(r[3], "> **Mind this**")
      compare(r[4], "> **Tip**")
      compare(r[5], "*shot.png*")
      compare(r[6], "`[[not a link]]` stays")
      compare(r[8], "[[in code]] ^id", "fenced code as written")
      compare(Links.readLink("wiki:Notes%23Themes"), { kind: "wiki", target: "Notes", heading: "Themes", url: "" })
      compare(Links.readLink("wiki:%23Top").target, "")
      compare(Links.readLink("md:sub%2Fb%20c.md%23Part").target, "sub/b c.md")
      compare(Links.readLink("cite:gero1996").key, "gero1996")
      compare(Links.readLink("https://x.org").url, "https://x.org")
      compare(Links.readable("no front matter\n---\nrule", null), "no front matter\n---\nrule")
    }

    function test_links_in_a_line() {
      var l = Links.inLine("see [[Session 1|the first]] and [[Notes#Themes]] or [web](https://x.org) [[#Top]]")
      compare(l.length, 4)
      compare(l[0].target, "Session 1")
      compare("see [[Session 1|the first]]".substring(l[0].inner[0], l[0].inner[1]), "the first")
      compare(l[1].target, "Notes")
      compare(l[1].heading, "Themes")
      compare(l[2].url, "https://x.org")
      compare(l[3].target, "")
      compare(l[3].heading, "Top")
      var md = Links.inLine("[the plan](../Plans/My%20Plan.md#Week)")[0]
      compare(md.target, "../Plans/My Plan.md")
      compare(md.heading, "Week")
      compare(Links.at(l, l[0].at), null, "a link's edge is the words around it")
      compare(Links.at(l, l[0].at + 3).target, "Session 1")
    }

    // A heading reached as Obsidian reaches it (2026-11-28): markup aside,
    // a section's #tag aside, and the nested form [[note#Part#Sub]].
    function test_a_heading_a_link_names() {
      var rows = Rows.derive("# Week 3 #essay\n## **Plan**\ntext\n# Later\n## Plan\n## Read [[Ong]] `ch. 2`")
      var line = function (r) { return r ? rows.indexOf(r) : -1 }
      compare(line(Links.headingRow(rows, "Plan")), 1, "the first heading that reads Plan, its stars aside")
      compare(line(Links.headingRow(rows, "plan")), 1, "case aside")
      compare(line(Links.headingRow(rows, "Week 3 essay")), 0, "a section's #tag, as Obsidian writes its link")
      compare(line(Links.headingRow(rows, "Week 3 #essay")), 0, "…or as it is written")
      compare(line(Links.headingRow(rows, "Later#Plan")), 4, "nested: the Plan under Later")
      compare(line(Links.headingRow(rows, "Nowhere#Plan")), 1, "a part that is not there: the last part anywhere")
      compare(line(Links.headingRow(rows, "Read Ong ch. 2")), 5, "a link's and code's marks aside")
      compare(Links.headingRow(rows, "Missing"), null)
      compare(Links.headingRow(rows, ""), null)
    }

    function test_a_file_url() {
      compare(Links.isAbs("/home/me/a.md"), true, "a POSIX root path is absolute")
      compare(Links.isAbs("C:/Users/me/a.md"), true, "a Windows drive path with / is absolute")
      compare(Links.isAbs("D:\\notes\\a.md"), true, "a Windows drive path with \\ is absolute")
      compare(Links.isAbs("human/Daily/2026-11-24.md"), false, "a vault-relative path is not absolute")
      compare(Links.isAbs(""), false, "empty is not absolute")
      compare(Links.fileUrl("/home/me/My Vault/a#1.pdf"), "file:///home/me/My%20Vault/a%231.pdf", "from /, each part encoded")
      compare(Links.fileUrl("C:/Users/me/My Vault/projects/2026-11-17 Does Time Slow Down.pdf"),
              "file:///C:/Users/me/My%20Vault/projects/2026-11-17%20Does%20Time%20Slow%20Down.pdf",
              "from a drive: three slashes, the colon kept")
      compare(Links.fileUrl("C:\\Users\\me\\My Vault\\a.pdf"), "file:///C:/Users/me/My%20Vault/a.pdf", "backslashes normalized")
      compare(Links.fileUrl("d:/notes/a.md"), "file:///d:/notes/a.md", "any drive")
      compare(Links.fileUrl("/home/me/C:/x.pdf"), "file:///home/me/C%3A/x.pdf", "a colon further in is encoded")
      compare(Links.fromFileUrl("file:///home/me/My%20Vault/a%231.pdf"), "/home/me/My Vault/a#1.pdf", "back to a POSIX path")
      compare(Links.fromFileUrl("file:///C:/Users/me/My%20Vault/a%231.pdf"), "C:/Users/me/My Vault/a#1.pdf",
              "back to a Windows drive path without a leading slash")
      // What Qt reads it as: the file, not a host.
      var u = new URL(Links.fileUrl("C:/Users/me/a b.pdf"))
      compare(u.host, "")
      compare(decodeURIComponent(u.pathname), "/C:/Users/me/a b.pdf")
    }

    function test_resolving() {
      var idx = Links.index(["human/Studies/IT-U/Session 1.md", "human/Archive/Session 1.md", "human/Reference/People/Ada.md",
                             "human/_Attachments/shot.png", "human/Daily/2022-01-01.assets/cat one.png", "human/Daily/2022-01-01.md"])
      compare(Links.resolve(idx, "Session 1", "human/Studies/IT-U/Other.md", true), "human/Studies/IT-U/Session 1.md",
              "the note's own folder first")
      compare(Links.resolve(idx, "Session 1", "human/Daily/2026-10-27.md", true), "human/Archive/Session 1.md",
              "else the shortest path")
      compare(Links.resolve(idx, "ada", "x.md", true), "human/Reference/People/Ada.md", "a name, case aside")
      var rooted = Links.index(["Ada.md", "human/Reference/People/Ada.md"])
      compare(Links.resolve(rooted, "Ada", "human/Reference/People/x.md", true), "Ada.md", "the vault's root first, as Obsidian")
      compare(Links.resolve(idx, "People/Ada", "x.md", true), "human/Reference/People/Ada.md", "a partial path ending a real one")
      compare(Links.resolve(idx, "shot.png", "human/Daily/2026-10-27.md", true), "human/_Attachments/shot.png", "an embed by name")
      compare(Links.resolve(idx, "2022-01-01.assets/cat one.png", "human/Daily/2022-01-01.md", false),
              "human/Daily/2022-01-01.assets/cat one.png", "a markdown image, beside its note")
      compare(Links.resolve(idx, "Nowhere", "x.md", true), "", "unresolved")
      compare(Links.resolve(idx, "../../../etc/passwd", "human/x.md", false), "", "never out of the vault")
    }
  

    function test_tables_and_image_rows() {
      var rows = Rows.derive("Before\n| Week | Topic |\n|---|:---:|\n| 1 | a \\| b |\n| 2 | c |\nAfter\n![[shot.png]]\n| not | a table |")
      compare(rows.map(function (r) { return r.kind }).join(","), "plain,table,table,table,table,plain,image,plain")
      compare(rows[3].tableRow, 2)
      compare(rows[3].tableStart, 1)
      compare(rows[3].tableLen, 4)
      compare(Rows.cells(rows[3].raw).join("/"), "1/a | b", "an escaped pipe stays in its cell")
      compare(Rows.aligns(rows[2].raw).join(","), "left,center")
      compare(Rows.aligns("|:--|--:|:-:|").join(","), "left,right,center")
      compare(rows[7].kind, "plain", "a line of cells with no line of dashes under it is words")
    }
  }
}
