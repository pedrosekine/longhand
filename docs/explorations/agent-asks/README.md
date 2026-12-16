# Reading what the agent asks (2026-12-10 – 12-16)

Pedro, twice: a card from the agent in the board's rail read
`file “2026-12-10 05 ITU HF Experimental Design Performance and Physiology” in Human Factors…`
(cut, and "file" read as "a file"), and the ◇ line under a task stopped at
`Are 'ÖH Christmas Part…`, with the task's opened card showing the
question nowhere.

## What was tried

Canvas: https://claude.ai/artifact/LPPf5u84QsUuzdGCDH9CSr (recordings from
the real page, in the project's files under `agent-card/`).

- Round 1. A: the whole card, always. B: short, opening in place under the
  keys or the mouse (as the ◇ lines did). C: a peek beside it on every
  move. Pedro: B pushes the cards below down, C pops up on every move.
- Round 2, under his rule — **moving never changes a card's height and
  never opens anything**. D: said whole at rest (tall in a narrow day). E:
  the dashboard's foot says it (far from the eye; he had missed the foot's
  place line already). F: asked for — `Alt+Enter` or a click shows it whole
  beside it, `Esc` or moving on puts it away.

## What was built (Pedro's pick: F, with D's short document line)

- A ◇ line and a card from the agent keep their size whatever the keys or
  the mouse do; only a card of the chat about it (`lit`) still opens it in
  place.
- `Alt+Enter` (`dashFollow`, which on an ask has no link to follow), a
  click, or "See it whole" in its menu: the peek (`WeekBoard.askPeekCard`,
  `page.askPeek`), drawn like the note's peek. A document: its first page,
  pages and maker, what filing does and why. A question: the box it is
  about, the whole question, its recommended answer. Its keys at its foot
  are words to click. `Esc`, an answer, or the keys moving close it.
- The document's card: its own name (no date, no `.pdf`), then
  `◇ file it in hf? · PDF · 38 pages`.
- The foot's keys, on an ask on the board: `Alt+Enter see it whole`.
- A task's card (`Margin.qml`, `page.cardAsks`): "The agent asks" with the
  whole question, its recommendation, "accept" / "decline" (`page.answerAsk`).

Live check: `tests/page/run.py --host qt --only agent_asks`.

Not yet: keys for the answers inside the task's card (they are clicks);
the peek on the week and list views (their rows are one line too).

![](1-document-peek.png)
![](2-question-peek.png)
![](3-task-card.png)
