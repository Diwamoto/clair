# ActivityBar

The left column that picks the sidebar panel: six glyphs in a 38 pt glass capsule only as tall as they are, in a 48 pt column.

- From `ClairAppShell.swift` `activityBar` / `ActivityBarButton`. Its six entries, in order: ファイル (folder), ファイルブラウザ (three columns), HTML ツール (hammer), 変更 (git branch), エージェント (two bubbles) and 実行とデバッグ (play). On is a `glass-capsule-selected` circle with a `chrome-ink` glyph; off is `text-muted`.
- Props: `active` (`folder`, `browser`, `tools`, `changes`, `agents`, `debug`).
- Clicking the current entry while the sidebar is hidden (⌘B) brings it back.
