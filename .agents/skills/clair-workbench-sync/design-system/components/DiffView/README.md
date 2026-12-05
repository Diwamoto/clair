# DiffView

A file's diff: a header, then editor-metric rows with a + / − and a 10% wash.

- From `ClairReviewViews.swift` `DiffView`. The header is 32 pt on `canvas` with a `line-hairline` bottom rule: the file icon, the mono path, +N in `success` and −N in `danger`, then the side pill (ステージ済み / 未追跡 in `success`, 変更 in `text-tertiary`, at 14%), 編集, side-by-side, 変更箇所 / 全文脈, the hunk count with ⌥↑ / ⌥↓, 「agent に送る」 and close.
- Rows are 19 pt, 12 pt mono, with two 44 pt number gutters in `line-number`. An added line is washed `success` at 10%, a removed line `danger` at 10%; the sign is coloured and the code keeps its syntax colours. Hunk headers are `text-muted`. Folded context is 「⋯ 変更のない N 行を表示」 on `surface`.
- Side by side, each half is opaque and clipped, and a missing line is `text-muted` at 6%.
- Review comments and suggestions sit under their line (see ReviewComment).
- Props: `path`, `rows` (`{k: "+" | "-" | " " | "@@" | "fold", old, new, text, count}`), `side`, `staged`, `header`, `style`.
