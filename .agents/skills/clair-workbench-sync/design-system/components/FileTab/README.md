# FileTab

**Not in the app since ADR-0046** (2026-12-25): tabs stand on their panes (PaneStackHeader). Kept for the older canvas screens.

One tab in the titlebar or the vertical tab column: a 26 pt capsule, 200 pt wide.

- From `ClairAppShell.swift` `FileTabButton`. Selected is `glass-capsule-selected` with `chrome-ink` text in `chrome-strong`. Hover is `glass-capsule-fill`. Unselected text is `text-tertiary`. A dirty file shows a 6 pt dot. Close shows on the selected or hovered tab only.
- `repo` (ADR-0046): the tab's repository, small (`micro`) after the name in its colour mixed 60 / 40 with white (4.5:1 on a selected tab too), cut at 76 pt. The name gives way first. Folded to an icon it is in the tooltip only.
- Props: `name`, `path`, `selected`, `dirty`, `repo` (`{name, color}`), `hovered`, `icon` (an Icon name for non-file tabs such as terminal, graph, diff), `provider` (an agent's terminal or chat), `width` (`fixed` 200, `fill` in the vertical column, `icon` folded to 32).
- Tabs never stretch or shrink to fit: a sibling opening must not move the others. Overflow scrolls sideways.
