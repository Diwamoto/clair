# PaneStackHeader

The tabs on top of a pane (ADR-0046): one 26 pt capsule in the 34 pt row per stacked pane, and per file and diff of an editor.

- From `ClairAppShell.swift` `PaneStackHeader`. The selected tab is `wash-medium` while the frame is focused and `wash-soft` otherwise; a hovered tab is `wash-soft`. The selected tab is in `text-primary`, at weight 600 while focused; the rest are `text-quiet`. The row is 8 in with 4 between tabs, which run 72–180 pt wide; when they no longer fit, the row scrolls and a count capsule at its end lists them all (the app; not drawn here). Close shows on the selected or hovered tab; an unsaved tab shows a dot there until hovered.
- A tab from another repository than the one chosen on the left ends in `· name`.
- Props: `tabs` (`label` plus `icon` / `path` / `provider`), `selected` (index), `focused`.
