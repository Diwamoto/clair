# PaneHeader

The 34 pt header over a pane with a single tab (terminal, agent, chat, preview, file): what runs there, a drag grip on hover, close on hover or focus.

- From `ClairAppShell.swift` `PaneHeaderView`: on `canvas` with a `line-hairline-faint` bottom rule. The label is `chrome` 13, at weight 500 in `text-secondary` when focused and `text-muted` otherwise. The grip is a 28 × 3 `line-strong` capsule. Dropping another pane's grip here swaps the two.
- Props: `label`, `icon` / `path` / `provider`, `focused`, `hovered`.
- An editor has it too, over its breadcrumb; the home screen has none. Two tabs or more: PaneStackHeader (ADR-0046).
