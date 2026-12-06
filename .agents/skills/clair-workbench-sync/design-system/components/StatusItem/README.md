# StatusItem

One status bar entry: bare text to read, or a capsule to press (`footerItem`).

- From `ClairAppShell.swift` `FooterItem`. Bare entries have 4 pt sides; capsules are 22 pt high with 8 pt sides in `glass-capsule-fill`. The hit area runs the bar's full height.
- Props: `capsule`, `icon`, `provider` (a ProviderIcon before the text, for the quota capsule), `meter` (percent left: adds the 48 × 5 quota bar and 「残りN%」, success up to half used, attention to 90 %, then danger), `tone` (`attention` for あなた待ち and 未保存, `danger` for a failed Git operation), `dot`, `children`.
- Hovering an item opens its popover (branch, sync, sessions, version) on a sheet.
