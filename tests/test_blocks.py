"""Cross-check the JS and Python block splitters over every fixture.

Run: python3 tests/test_blocks.py   (needs node on PATH for the JS side)
"""
import json
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "agent"))
import blocks  # noqa: E402

JS_SHIM = """
const fs = require('fs');
let src = fs.readFileSync(process.argv[1], 'utf8').replace('.pragma library', '');
const m = {};
new Function('module', src + '\\nmodule.split = split;')(m);
process.stdout.write(JSON.stringify(m.split(fs.readFileSync(0, 'utf8'))));
"""


def js_split(text: str) -> list[dict]:
    out = subprocess.run(["node", "-e", JS_SHIM, str(ROOT / "plugin-page" / "Blocks.js")],
                         input=text.encode(), capture_output=True, check=True)
    return json.loads(out.stdout)


# The JS hash reads the bytes as it goes (2026-12-09); the same hashes as
# over the bytes `utf8` makes, a lone surrogate included, and as Python's.
FNV_SHIM = """
const fs = require('fs');
let src = fs.readFileSync(process.argv[1], 'utf8').replace('.pragma library', '');
const m = {};
new Function('module', src + '\\nmodule.fnv1a = fnv1a; module.utf8 = utf8;')(m);
let seed = 11;
const rnd = n => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n; };
const whole = s => { try { encodeURIComponent(s); return true } catch (e) { return false } };
const units = [0x61, 0x20, 0x0a, 0x7f, 0x80, 0xe9, 0x7ff, 0x800, 0x2028, 0xfffd, 0xffff,
               0xd83d, 0xdcc5, 0xd800, 0xdbff, 0xdc00, 0xdfff, 0x1f4c5];
const bytes = s => { let h = 0x811c9dc5; for (const b of m.utf8(s)) h = Math.imul(h ^ b, 0x01000193) >>> 0;
                     return ('0000000' + h.toString(16)).slice(-8); };
const out = { bad: [], valid: [] };
for (let n = 0; n < 4000; n++) {
  let s = '';
  for (let k = rnd(12); k > 0; k--) s += String.fromCodePoint(units[rnd(units.length)]);
  if (m.fnv1a(s) !== bytes(s)) out.bad.push(s);
  if (whole(s) && out.valid.length < 300) out.valid.push([s, m.fnv1a(s)]);
}
process.stdout.write(JSON.stringify(out));
"""


def fnv_fuzz() -> int:
    out = subprocess.run(["node", "-e", FNV_SHIM, str(ROOT / "plugin-page" / "Blocks.js")],
                         capture_output=True, check=True)
    got = json.loads(out.stdout)
    wrong = [s for s, h in got["valid"] if blocks.fnv1a(s) != h]
    if got["bad"] or wrong or len(got["valid"]) < 100:
        print(f"FNV fuzz: {len(got['bad'])} differ from the bytes, {len(wrong)} from Python ({len(got['valid'])} compared)")
        return 1
    print(f"ok fnv1a: the bytes' hash over 4000 strings, Python's over {len(got['valid'])}")
    return 0


def main() -> int:
    failures = 0
    for fx in sorted((ROOT / "tests" / "fixtures").glob("*.md")):
        text = fx.read_text()
        py = blocks.split(text)
        js = js_split(text)
        if py != js:
            failures += 1
            print(f"MISMATCH {fx.name}\n  py={json.dumps(py, ensure_ascii=False)}\n  js={json.dumps(js, ensure_ascii=False)}")
        else:
            print(f"ok {fx.name}: {len(py)} blocks")

    # Spot checks on the mixed fixture: the shape the rest of the system relies on.
    mixed = blocks.split((ROOT / "tests" / "fixtures" / "mixed.md").read_text())
    kinds = [b["kind"] for b in mixed]
    expect = ["frontmatter", "paragraph", "heading", "paragraph", "item", "item", "item",
              "callout", "callout", "paragraph", "item", "item", "paragraph"]
    if kinds != expect:
        failures += 1
        print(f"KINDS {kinds}\n  expected {expect}")
    privates = [b["kind"] for b in mixed if b["private"]]
    if privates != ["frontmatter", "callout"]:
        failures += 1
        print(f"PRIVATE {privates}")
    if mixed[4]["text"] != "- [ ] draft the DORO one-pager by friday\n  with a note underneath":
        failures += 1
        print(f"ITEM {mixed[4]['text']!r}")
    # A private callout under a list item, indented, or after a paragraph's
    # line is private as task.py reads it
    # (2026-12-09): the dashboard's lock and what the agent sees agree.
    priv = blocks.split((ROOT / "tests" / "fixtures" / "private.md").read_text())
    leaked = [b["text"] for b in priv if not b["private"] and ("SECRET" in b["text"] or "clinic" in b["text"])]
    public = [b["text"] for b in priv if not b["private"]]
    if leaked or public != ["# Private parts, wherever they stand", "- Health", "  - [ ] a public step",
                            "a line after it without a marker is not its", "- nor a list", "A paragraph",
                            "> a plain quote", "A public line?"]:
        failures += 1
        print(f"PRIVATE PARTS leaked={leaked}\n  public={public}")
    if blocks.fnv1a("") != "811c9dc5" or blocks.fnv1a("a") != "e40c292c":
        failures += 1
        print("FNV vectors wrong")
    failures += fnv_fuzz()

    print("FAIL" if failures else "PASS")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
