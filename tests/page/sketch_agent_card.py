#!/usr/bin/env python3
"""Pictures for the agent-card sketches (2026-12-10, Pedro: a card in the
board's FROM THE AGENT rail cut its words short). Not a test: it builds the
board with one document to file, then shoots each way of saying it.

Run: python3 tests/page/sketch_agent_card.py OUT_DIR [variants…]"""
import datetime as dt
import json
import os
import pathlib
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import run  # noqa: E402

run.HOST = "qt"
out = pathlib.Path(sys.argv[1])
variants = sys.argv[2:] or ["", "A", "B", "C"]
out.mkdir(parents=True, exist_ok=True)
sys.path.insert(0, str(run.ROOT / "tests"))
from test_documents import pdf  # noqa: E402

W, H = 1406, 850
p = run.Page()
try:
    day = lambda n: (dt.date.today() + dt.timedelta(days=n)).isoformat()  # noqa: E731
    pd = p.vault / "agents" / "longhand" / "knowledge" / "projects"
    pd.mkdir(parents=True, exist_ok=True)
    today = dt.date.today()
    (pd / "hf.md").write_text(f"# Human Factors & Ergonomics\n\n- Tag: `#hf`\n  - {today:%a %d %b}: 00:05–23:55 (ITU)\n")
    (pd / "thesis.md").write_text("# Master Thesis\n\n- Tag: `#thesis`\n")
    (p.daily / f"{run.YDAY}.md").write_text(run.header(run.YDAY) + "## Errands\n\n"
        "- [ ] Call the landlord\n- [ ] Renew the bus ticket\n"
        f"- [ ] Read Wickens ch. 3 #hf ⏳ {day(0)}\n- [ ] Book the eye tracker #hf ⏳ {day(1)}\n"
        f"- [ ] Method chapter draft #thesis ⏳ {day(2)}\n- [ ] Ask about the rubric #hf ⏳ {day(3)}\n")
    (p.daily / f"{run.TODAY}.md").write_text(run.header(run.TODAY) + "# Human Factors & Ergonomics #hf\n\nExperimental design today.\n")
    inbox = p.tmp / "Downloads"
    slides = pathlib.Path(os.environ.get("SKETCH_PDF", ""))
    if slides.is_file():
        import shutil
        shutil.copy(slides, inbox / "05_ITU_HF_Experimental_Design_Performance_and_Physiology.pdf")
    else:
        pdf(inbox / "05_ITU_HF_Experimental_Design_Performance_and_Physiology.pdf",
            ["Human Factors & Ergonomics", "05 Experimental Design: Performance and Physiology", "ITU, winter term"],
            pages=38, creator="PowerPoint")
    p.open_fresh()
    p.resize(W, H)
    p.call("dash")
    p.call("setOrder", "board")
    p.call("refreshProposals")
    rows = lambda: json.loads(p.call("dashRows"))  # noqa: E731
    p.wait(lambda: any(r["kind"] == "proposal" and r.get("file") for r in rows()), 15)
    fi = next((n for n, r in enumerate(rows()) if r["kind"] == "proposal" and r.get("file")), -1)
    print("file row", fi, rows()[fi] if fi >= 0 else rows())
    print("place", p.call("dashPlace"))

    LEFT, DOWN, UP = 0x01000012, 0x01000015, 0x01000013
    frame = [0]

    def shot(name, frames=None):
        time.sleep(0.9)
        p.call("shot", str(out / f"{name}.png"))
        time.sleep(0.2)

    def where(title):
        return json.loads(p.call("sketchCard", title))

    for v in variants:
        tag = v or "0"
        p.call("cardSketch", v)
        p.call("__mouse", "move", 1300, 700)
        p.wait(lambda: any("Wickens" in str(r.get("text")) for r in rows()), 10)
        wick = next((n for n, r in enumerate(rows()) if "Wickens" in str(r.get("text"))), None)
        if wick is None:
            print([r.get("text") or r.get("say") for r in rows()])
        p.call("dashFocus", wick)
        shot(f"{tag}-1-resting")
        # The keys: into the rail, down onto the card.
        p.call("dashKey", LEFT, 0)
        shot(f"{tag}-2-rail")
        p.call("dashKey", DOWN, 0)
        shot(f"{tag}-3-rail")
        p.call("dashKey", DOWN, 0)
        print(tag, "focus on", rows()[int(p.call("dashFocusAt"))].get("say"))
        shot(f"{tag}-4-keys-on-it")
        # The mouse: the keys back on a day, the pointer over the card.
        p.call("dashFocus", wick)
        time.sleep(0.4)
        c = where("")
        print(tag, "card at", c)
        if c:
            p.call("__mouse", "move", c["x"] + c["w"] // 2, c["y"] + 12)
            shot(f"{tag}-5-mouse-on-it")
            p.call("__mouse", "move", 1300, 700)
    run.summary()
finally:
    p.close()
