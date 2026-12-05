# AgentRow

A running agent in the エージェント panel: who it is, what it is doing, and whether it needs you (ADR-0036).

- From `ClairReviewViews.swift` `sessionRow`. A 30 pt tile at radius 9 holds the provider's mark on its tint at 16% (a terminal glyph on `surface-active` for a plain terminal). A 10 pt state dot sits on its corner, ringed 2 pt in `panel`: あなた待ち `attention`, 作業中 `success` (pulsing), 完了・未読 white with the title bold, 止まった `danger`, 待機 no dot.
- Line 1 is what it is doing now (`sidebar`, `text-primary`) and the elapsed time. Line 2 is the detail (a terminal agent's starts with 「ターミナル」), in `attention` while it waits on you, `danger` when it stopped, otherwise `text-tertiary`.
- Hover shows ターミナルで開く and close. ⌘-click opens it beside.
- Props: `provider`, `state` (`waiting`, `working`, `done`, `stopped`, `idle`), `title`, `detail`, `elapsed`, `selected`. The tile tint uses `provider-claude` for every provider here; the app takes each provider's own tint.
