# StatusItem

One status bar entry: bare text to read, or a capsule to press (`footerItem`).

- From `ClairAppShell.swift` `FooterItem`. Bare entries have 4 pt sides; capsules are 22 pt high with 8 pt sides in `glass-capsule-fill`. The hit area runs the bar's full height.
- Props: `capsule`, `icon`, `tone` (`attention` for あなた待ち and 未保存, `danger` for a failed Git operation), `dot`, `children`.
- Hovering an item opens its popover (branch, sync, sessions, version) on a sheet.
