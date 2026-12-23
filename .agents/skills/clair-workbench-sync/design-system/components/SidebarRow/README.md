# SidebarRow

A row in any sidebar panel: inset 8, a rounded 26 pt row with its text at 16 pt and 12 pt per level.

- From `ClairSidebar.swift` `SidebarRow`. Hover is `wash-selected`, and selected is `glass-card-selected` at `radius-card`. Each level draws a 1 pt `glass-guide` line under its ancestor's chevron. Text is `sidebar` 14.
- Props: `label`, `depth`, `selected`, `chevron` (true = open, false = closed, omitted = none), `icon` (an Icon name) or `file` with `folder` (a FileIcon), `ink` / `iconInk` (text colours), `strong` (semibold label: the selected file, and the explorer's project root and added-folder section rows, which take `text-primary` ink and no icon), `detail`, `trailing` (shown at the right, e.g. a time or a hover action), `tall` (a two-line row grows instead of keeping 26), `avatar` (`{name, color}`: a MateAvatar at 18 in the icon slot, for a Mate channel row), `leaf` (a file in a tree: keeps the empty 10 pt chevron slot so it lines up with its sibling folders, as the explorer and 変更 panel do).
