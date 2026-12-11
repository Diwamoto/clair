# SidebarState

An empty section or panel: the Popover's state line on a card, instead of a bare muted sentence.

- From `ClairSidebar.swift` `SidebarState` (it draws `FooterState`): a 24 pt icon tile, the state in `chrome-strong` `text-primary`, and how to fill it in `chrome` `text-tertiary`, on `wash-faint` with a `line-hairline-faint` edge, `radius-card`, inset 8.
- Used for 起動中のエージェントはありません, 履歴はありません, 変更はありません, ブレークポイントはありません, マイツール / よく使う項目はまだありません, and the idle debug panel.
- Props: `icon`, `tint` (a token name, e.g. `danger`), `title`, `detail`.
