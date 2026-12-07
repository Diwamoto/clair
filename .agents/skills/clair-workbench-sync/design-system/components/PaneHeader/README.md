# PaneHeader

The 34 pt header over a terminal, agent, chat or preview pane: what runs there, a drag grip on hover, close on hover or focus.

- From `ClairAppShell.swift` `PaneHeaderView`: on `canvas` with a `line-hairline-faint` bottom rule. The label is `chrome` 12, at weight 500 in `text-secondary` when focused and `text-muted` otherwise. The grip is a 28 × 3 `line-strong` capsule. Dropping another pane's grip here swaps the two.
- Props: `label`, `icon` / `path` / `provider`, `focused`, `hovered`.
- Editor panes have no header; they keep their breadcrumb.
