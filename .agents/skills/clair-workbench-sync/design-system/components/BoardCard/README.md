# BoardCard

A TODO on the board, with the agent working on it.

- From `ClairConciergeViews.swift` `card`: 10 pt padding on `canvas` at `radius-card` with a `line-strong` edge. Selected is `surface-active` with `line-ring`. A card whose Project is open wears that Project's `group-*` colour instead: 11% fill and 40% edge over `canvas`, 18% and 70% when selected. A card waiting on you wears a 2 pt `attention` ring.
- The title is `sidebar` (`text-tertiary` once done). Then the state dot and label (実行中 `success`, 判断待ち / 承認待ち `attention`, 完了 `text-muted`, 未完了 `danger`) · Project, and the agent's last screen lines in 9 pt mono on `wash-soft` with a `line-hairline` edge.
- A finished card shows its report instead (ADR-0042): 結果, 内容 (理由 when unfinished), then 確認 / 成果物 / 未了 when the agent wrote them, PR with what Clair read of its CI (CI 通過 `success`, CI 失敗 `danger`, CI 実行中 `attention`, CI なし and 閉じた `text-muted`, マージ済み `text-secondary`), and 判断. 未了 is `attention` unless it is なし. Actions are 22 pt hairline buttons: 判断する(N 問), or 実行 for a card nobody has started. ↗ opens the terminal.
- Clicking opens its decision sheet, or a Quick Look of its agent.
- A finished card's rows sit in an inset box: wash-soft, a hairline, radius-control, 6 × 8 padding.
- Props: `title`, `state` (`running`, `blocked`, `done`, `failed`, or none for not started), `asking`, `project`, `agent`, `screen`, `note`, `checked`, `output`, `pending`, `pr`, `ci` (`passing`, `failing`, `pending`, `none`, `merged`, `closed`), `selected`.
