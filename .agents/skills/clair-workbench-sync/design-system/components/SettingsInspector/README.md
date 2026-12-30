# SettingsInspector

Settings (⌘,), beside a live workbench: a change shows in the panes at once.

- From `ClairAppShell.swift` `settingsPanel`: it takes the sidebar's place, 400 wide (`panel`). It has no sheet of its own and no ✕; Esc or the settings icon closes it, and the panes stay usable.
- Head, `row-large`: inside a section, ‹ (back to the list) and the section's 20 pt icon; then 設定 or the section in `label-strong`. Under it the 32 pt search well (`radius-control`) 「設定を検索」, which searches the palette's settings rows.
- It opens on the section list: three groups (一般 · エディタ · ターミナル / AIプロバイダー · 通知 · スケジュール · モバイル / 使用状況 · アップデート) of 44 pt rows with the icon, the name and a chevron, in `wash-soft` boxes at `radius-card`, 16 apart. A section shows its SettingsCards 16 apart. 使用状況 opens as an editor tab instead.
- Without `panel` it is the floating inspector of ADR-0040, with its sheet and ✕. The app no longer has it; it stays for the older canvas screen (`Settings`).
- Props: `panel`, `section` (empty for the list), `query`, `children` (the section's cards), `style`.
