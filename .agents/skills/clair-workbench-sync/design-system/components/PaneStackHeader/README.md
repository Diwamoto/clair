# PaneStackHeader

The tabs on top of a pane (ADR-0046): one 26 pt capsule in the 34 pt row per stacked pane, and per file and diff of an editor.

- From `ClairAppShell.swift` `PaneStackHeader`. The selected tab is `wash-selected` while the frame is focused and `wash-medium` otherwise; a hovered tab is `wash-soft`. Tabs run 72–180 pt wide. Close shows on the selected or hovered tab; an unsaved tab shows a dot there until hovered.
- A tab from another repository than the one chosen on the left ends in `· name`.
- Props: `tabs` (`label` plus `icon` / `path` / `provider`), `selected` (index), `focused`.
