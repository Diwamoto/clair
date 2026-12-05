# DecisionSheet

An agent's questions about a card, answered all at once (ADR-0030).

- From `ClairDecisionSheet.swift`: 420 wide, at most 560 tall, on `canvas`, floating in the window's bottom-right.
- Header: an `attention` dot while pending, the title (`title`), close, and 「N 問。推奨を選んだ状態で開いています。」.
- Each question is a card on `surface` at `radius-card` with a `line-strong` edge. It has a number in `text-muted`, the prompt in `sidebar` 600 and context in `text-secondary`. Options are 8 × 10 rows at `radius-control`: picked is `surface-active` with a `line-ring` edge, otherwise a `line-hairline-faint` edge. 推奨 is a `success` capsule at 16%. An option can embed a 180 pt HTML preview. Every question ends with a 補足 field, then comes the overall comment.
- Footer, 52 pt: 「回答は質問した agent に届きます」, then 「まとめて回答」 (the solid button, ⌘Return). An answered sheet is read-only and says 回答済み.
- Props: `title`, `answered`, `questions` (`{prompt, context, kind: single | multi | text, options: [{label, detail, recommended, picked}]}`).
