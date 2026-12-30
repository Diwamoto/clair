# MateReport

A finished or stopped request's report, inside a message (ADR-0042).

- From `ClairMateViews.swift` `report`: up to 720 wide, `wash-soft` at `radius-card` with a `line-edge` edge. The bar (44) is the only colour: `success` 「完了の報告」 or `danger` 「止まった」 at 10%, with an 18 disc.
- Body, 16 in with 12 between: what came of it in `title`; 確認 · 成果物 · 残り (a 56 label column, 残り in `attention`; an empty one is left out); the PR with its CI as a capsule; the files as MateFile cards, at least 220 wide.
- Props: `failed`, `title`, `note`, `checked`, `output`, `pending`, `pr`, `ci`, `files`.
