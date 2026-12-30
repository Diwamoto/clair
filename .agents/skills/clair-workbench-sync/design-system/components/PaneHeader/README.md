# PaneHeader

The 34 pt header over a pane with a single tab (terminal, agent, chat, preview, file): what runs there, a drag grip on hover, close on hover or focus.

- From `ClairAppShell.swift` `PaneHeaderView`: on `canvas` with a `line-separator` bottom rule. The label is `detail` 13, at weight 600 in `text-primary` when focused and `text-quiet` otherwise. 8 between its parts, 8 in on the right. The grip is a 28 × 3 `line-edge` capsule. Dropping another pane's grip here swaps the two.
- Props: `label`, `icon` / `path` / `provider`, `focused`, `hovered`.
- An editor has it too, over its breadcrumb; the home screen has none. Two tabs or more: PaneStackHeader (ADR-0046).
