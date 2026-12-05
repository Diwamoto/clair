# BoardChip

A filter or action chip in the board's header: hairline at rest, filled while it narrows the board.

- From `ClairConciergeViews.swift` `Chip`: 26 pt, 10 pt sides, `chrome` at `radius-card`. Off is `text-secondary` with a `line-strong` edge; on is `text-primary` on `wash-strongest` with a `line-ring` edge.
- Used for あなた待ち (with its dot and count), the Project menu and 依頼する.
- Props: `on`, `dot` (a colour), `count`, `menu` (adds a chevron), `children`.
