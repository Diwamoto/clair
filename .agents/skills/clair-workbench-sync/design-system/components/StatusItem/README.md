# StatusItem

One status bar entry: bare text, to read or to press (`footerItem`).

- From `ClairAppShell.swift` `FooterItem`. What you read has 4 pt sides, what you press (`capsule`) 8 pt. Neither is filled at rest; `wash-soft` shows only under the pointer. The hit area runs the bar's full height.
- Props: `capsule`, `icon`, `provider` (a ProviderIcon before the text, for the quota capsule), `meter` (percent left: adds the 48 × 5 quota bar and 「残りN%」, success up to half used, attention to 90 %, then danger), `tone` (`attention` for あなた待ち and 未保存, `danger` for a failed Git operation), `dot`, `children`.
- Hovering an item opens its popover (branch, sync, sessions, version) on a sheet.
