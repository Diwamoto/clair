# SettingsInspector

Settings (⌘,) as an inspector floating over the live workbench (ADR-0040).

- From `ClairAppShell.swift` `settingsInspector`: 400 wide on the palette sheet (`glass-sheet-fill`, radius 18, `shadow-overlay`), 20 pt from the right, from 4 pt under the titlebar to 10 pt above the status bar. The workbench stays visible and undimmed but takes no input; clicking it, Esc or ✕ closes settings.
- Header, 48 pt: inside a section, ‹ (back to the list) and the section's 20 pt icon; the title (`title`, 設定 or the section); ✕ in `text-quiet`. Then the 32 pt search well (`radius-control`) 「設定を検索」, which searches the palette's settings rows.
- It always opens on the section list: three groups (一般 · エディタ · ターミナル / AIプロバイダー · 通知 · モバイル / 使用状況 · アップデート) of 48 pt rows with the icon, the name and a chevron, in `wash-soft` boxes. A section shows its SettingsCards 16 apart. 使用状況 opens as an editor tab instead.
- Props: `section` (empty for the list), `query`, `children` (the section's cards), `style`.
