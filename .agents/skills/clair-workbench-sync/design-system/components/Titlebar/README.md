# Titlebar (the tab column)

**Not in the app since ADR-0046** (2026-12-25): tabs stand on their panes (PaneStackHeader). Kept for the older canvas screens.

Since 2026-12-15 (`fa364cc2`) Clair has no titlebar strip: the Project tab groups live in the tab column, the only layout.
`Clair.Titlebar` is kept as the name screens mount, and draws `Clair.TabColumn`.

- From `ClairAppShell.swift` `tabColumn` / `tabColumnSlot`. 240 pt wide at the window's left edge, left of the activity bar,
  from the window's top down to the status bar (which spans the whole window). The traffic lights sit in its 48 pt top.
- Top to bottom: the search field (`palette.search`), the Project groups as vertical `TabGroup`s 12 pt apart and `+`
  (フォルダを開く), then at the bottom the screen switch (ボード ⇄ IDE), タブ列をたたむ, the palette and settings, 4 pt apart.
- Mounted anywhere in a `Wallpaper.is-screen`, it takes the left 240 pt and moves the rest of the screen right of it;
  the panels rise to the window's top (10 pt inset), since there is no strip above them.
- Folded (an icon rail as wide as the activity bar) and the hover peek are not drawn here.
- With `tabs` (ADR-0046, not shipped yet): no Project groups, no `+`, no screen switch. One flat list of FileTabs in on-screen
  order, 4 pt apart, each with its `repo`. Changing the repository in the status bar never changes this list.
- Props: `tabs` (FileTab props) or `groups` (TabGroup props; `vertical` is forced), `board`, `waiting`, `palette`, `settings` (the on state of those buttons).
