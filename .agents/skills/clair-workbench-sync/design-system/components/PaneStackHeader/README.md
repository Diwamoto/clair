# PaneStackHeader

The header of a pane stack: one 26 pt capsule tab per stacked pane in the 34 pt row.

- From `ClairAppShell.swift` `PaneStackHeader`. The selected tab is `wash-selected` while the frame is focused and `wash-medium` otherwise; a hovered tab is `wash-soft`. Tabs run 72–180 pt wide. Close shows on the selected or hovered tab.
- Props: `tabs` (`label` plus `icon` / `path` / `provider`), `selected` (index), `focused`.
