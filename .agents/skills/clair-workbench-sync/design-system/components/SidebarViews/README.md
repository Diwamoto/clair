# SidebarViews

What stands at the top of the sidebar over every panel: the traffic lights, the fold button, and one row of view icons.

- From `ClairAppShell.swift` `sidebarTop` and `SidebarViewFace` (ADR-0046). It took the place of the tab column, the activity bar and the screen switch.
- The first 48 pt hold the lights and the fold button (⌘B). Under them the views are 32 pt squares 40 apart, 8 pt from the panel's edge, over a `line-separator` rule: 依頼, ファイル, 検索 (⌘⇧F), 変更, HTML ツール, ほか (ファイルブラウザ, 実行とデバッグ), 設定 (⌘,).
- The view on show has `wash-medium` and `text-primary`; the others are `text-quiet` with no fill. The `attention` dot on 依頼 says an agent waits on you while another view is open.
- `folded`: the panel is 80 pt wide, and the fold button and the views stand as a column under the lights.
- A screen does not mount it alone: give `SidebarPanel` a `view`.
- Props: `on`, `folded`, `waiting`.
