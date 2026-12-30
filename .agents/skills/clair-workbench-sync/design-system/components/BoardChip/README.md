# BoardChip

A filter or action chip in the board's header: hairline at rest, filled while it narrows the board.

- From `ClairConciergeViews.swift` `Chip`: 24 pt, 12 pt sides, `detail` at `radius-card`. Off is `text-primary` with a `line-edge` edge; on is `text-primary` on `wash-strong` with a `line-focus` edge.
- Used for あなた待ち (with its dot and count), the Project menu and 依頼する.
- Props: `on`, `dot` (a colour), `count`, `menu` (adds a chevron), `children`.
