# Menu

Clair's own right-click menu (never NSMenu): a sheet with 24 pt rows inside 4 pt padding.

- From `ClairContextMenu.swift` `MenuPanel`. 220–320 wide. A menu that acts on one object names it on top (`detail-strong`), with its path in `text-quiet` truncated at the head, and a rule under it.
- Rows: `detail` in `text-primary`; the hovered row is `wash-medium` at `radius-card`. Shortcuts and the submenu chevron are `text-quiet`. Disabled rows stay `text-quiet`. The destructive row comes last, in `detail-strong` `text-primary`, never red.
- A submenu shares the panel's right edge and lines its first row up with the row that opened it. The tab-group menu adds the 「色を変更」 row, which opens an HSB picker in place.
- Opens in 90 ms from the corner nearest the pointer and flips to stay 8 pt inside the window.
- Props: `title`, `sub`, `entries` (`{label, shortcut, disabled, destructive, submenu, active}`, `"-"` for a rule, `{color}` for the colour row).
