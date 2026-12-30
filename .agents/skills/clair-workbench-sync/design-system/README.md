Clair is a native macOS workbench for running coding agents beside an editor and terminals, with an iOS companion. These rules come from its SwiftUI code (`packages/ClairDesignSystem`, `apps/mac/ClairAppKit`). Where this system and the code disagree, the code is right: rebuild with `build_design_system.py` rather than editing a value here.

## Content

- Write the UI in Japanese. Keep identifiers, paths, commands, keys and product names as they are (`main`, `⌘⇧F`, `Claude Code`).
- Plain, short, polite statements. Questions end in 「？」 and offer what to do next: 「何をしますか？」, 「この判断シートは見つかりません」. No exclamation marks, no emoji, no marketing tone.
- A control says what it does, not how: 「フォルダを開く」, 「まとめて回答」, 「ターミナルで開く」. A count says what it counts: 「あなた待ち 2」, 「未保存 1」.
- Empty states state the fact and, at most, the one thing to do: 「通知はありません」. Never decorate an empty panel.
- Don't uppercase or letter-space text. The one exception is the sidebar heading (`sidebar-heading`, tracked 0.6).

## Visual foundations

### Material: Liquid Glass, always dark

- The window is a black wallpaper (`glass-wallpaper-top` → `glass-wallpaper-bottom`, with a `glass-wallpaper-glow` at 15% / 10%). Chrome floats on it as glass panels inset `glass-inset` (8) from each other and from the window edge.
- A glass panel (sidebar, activity rail) is `glass-panel-fill` over a 28 pt blur at 170% saturation, with a `line-edge` hairline, a `glass-rim` top highlight, `radius-panel` (16) and `shadow-panel`. Use `Clair.GlassPanel variant="panel"`.
- An overlay (menu, notice, dialog) is a sheet: `glass-sheet-fill`, the same blur, edge and rim, `radius-card` (12), `shadow-overlay`. The centred 560 pt overlays (palette, quick open) take `radius-panel` (16).
- Reading surfaces are never see-through. The editor, terminal, diff and every split pane sit on opaque `canvas` (#282c34) in a pane card of `radius-panel`. A focused pane's edge is `glass-rim`; others are `line-edge`. The chat pane alone sits a step darker on `chat-ground`.
- The Mac always draws dark. The light theme exists only for the iOS app when the phone is in light mode. With 「透明度を下げる」 on, the system makes the materials opaque; Clair has no switch of its own.

### Colour carries meaning, never decoration

- Chrome is greyscale: surfaces, glass and two inks: `text-primary` for names, what is read and buttons, `text-quiet` for notes and icons; a disabled control is its ink at 40%. Focus, selection and hover never take a hue: selection is `wash-medium`, hover is `wash-soft`, pressed or on is `wash-strong`.
- `success`, `attention` and `danger` say something:
  - diff lines, debug marks and agent state: 作業中 = `success`, あなた待ち = `attention`, 止まった = `danger`, 完了・未読 = a white dot;
  - 推奨 in a question = `success`;
  - unsaved files and context at 80% or more = `attention`.
- Tab-group identity is the one place a hue labels something. Use `group-*` at 16% fill and 50% edge for the active group's vessel, 7% and 24% for the others.
- The board's cards (and its その他のエージェント rows) wear their Project's group colour: 11% fill and 40% edge, 18% and 70% when selected, over `canvas`. A card with no open Project stays grey.
- The usage screen may paint each card with its own accent (blue, purple, orange, amber). Activity uses 10 steps of green; the top three costs are gold, silver and bronze.
- Inside the settings inspector (ADR-0040), the section icons and a switch that is on take the group colours. Nowhere else.
- `provider-claude` is Claude Code's mark, never an accent.

### Type

- Two families only: `sans` (SF Pro, with Hiragino for Japanese) and `mono` (SF Mono). The editor and terminal font is the user's setting and sits outside this scale.
- Four sizes and two weights (ADR-0047): `title` 16 / 600, `body` 16 / 400, `label` 14 / 400 and `label-strong` 14 / 600, `detail` 13 / 400 and `detail-strong` 13 / 600. Nothing is smaller than 13, and 500 and 700 are not used.
- `body` is what is read in a conversation; `label` names a thing (a row, a button); `detail` annotates it (a time, a count, a hint, the status bar). Section headings are `sidebar-heading` (13, 600, tracked 0.6, `text-quiet`).

### Space, size, shape

- Spacing steps are 4 / 8 / 12 / 16 / 24 / 32 / 48 (`space-*`): 4 inside a control, 8 between things that belong together, 12 inside a card, 16 a panel's gutter. The status bar and the breadcrumb keep their own sizes (owner, 2026-12-30). A row or control takes one of three heights: `row-compact` 24, `row-control` 32, `row-large` 48.
- The frame: a `chrome-titlebar` of 48 above, a `chrome-status-bar` of 26 below, and a column of 48 on the left for the activity bar. The sidebar defaults to `sidebar-width` 288.
- Radii: `radius-control` 8, `radius-card` 12 (overlays too), `radius-panel` 16. An inner radius is the outer radius minus the padding between them.
- Anything you press is a capsule (`radius-pill`): tabs, buttons, segmented controls, status bar items. A surface has at most one filled primary (`Clair.Button variant="solid"`): `text-primary` as its fill, dark words, `row-control` high. Any other button is `wash-soft`; one that is on, and the confirm of a dialog, is `wash-strong`. A destructive action is weight 600, not red.
- Where you type is a well cut into the glass (`glass-well-fill` + `line-separator`), never a raised box. The titlebar search is a 32 pt pill well; other fields take `radius-card`, and sidebar fields `radius-control`.
- Don't draw 1 pt rules under the titlebar, above the status bar, or between tabs and groups. Space separates them. A pane header keeps a `line-separator` bottom rule.

### States and motion

- Hover: `wash-soft` over the control, fading in over `duration-overlay` (90 ms). Pressed: `wash-strong` and a scale of `scale-press` (0.97), without bounce.
- Focus: a `line-focus` outline.
- An empty section or panel: one `Clair.SidebarState` (a tile, what is empty, how to fill it), never a bare muted sentence. `Clair.SidebarNote` is for loading and passing states.
- Budgets: a screen change takes `duration-screen` (160 ms); an overlay, panel or menu takes `duration-overlay` (90 ms). Overlays open from 0.97 scale near the pointer, and closing is not animated. With reduced motion, everything stops.
- Back of the line: the Mate list's foot is the near end and its top the far one. When the owner sends words into a request, its row sinks (scale 0.9, opacity 50%), passes behind the other rows to the top and comes up again there, in 0.5 s with no bounce, while the others close up. Only sending moves rows this way: a search, a poll or a drop reorders at once.

## Iconography

- The app uses SF Symbols at the chrome size, in the ink of the text beside it: 16 in the activity bar, 14 in the titlebar, 12–13 in rows. SF Symbols cannot ship outside Apple platforms, so `Clair.Icon` draws stroke stand-ins with the same names. Treat them as placeholders for the real symbol, never as new icons. The git branch is the app's own `GitBranchGlyph` path.
- File and language icons come from `FileIcon.swift`'s table. Languages show their Simple Icons mark (CC0, the copy the app ships, drawn 1.4× the point size); everything else shows a glyph. They are monochrome and take the caller's ink (`Clair.FileIcon`).
- Provider marks: the app draws Claude's own tray symbol in `provider-claude`. Outside the app, `Clair.ProviderIcon` falls back to a glyph, as the code does when the symbol is missing.
- No emoji, anywhere.

## Building screens

- Put a screen on `Clair.Wallpaper`: a `Clair.SidebarPanel` with the row of screen icons at its head (canvas `RefineMain`), the pane cards (`Clair.Pane`) inset by 8, then the `Clair.StatusBar` (26). The older screens have a `Clair.Titlebar` column and a `Clair.ActivityBar` in place of that row.
- Open each sidebar panel with its head (`SidebarPanel` `title`/`icon`), and build it from `SidebarHeading`, `SidebarRow`, `SidebarState`, `SidebarNote` and `SidebarAction`. They share one geometry: an 8 pt inset, 24 pt rows, text at 16 pt, 16 pt per level.
- The Mate screen: the request list on the left, the open request in the middle. The list is `MateRow`s under `SidebarHeading`s. The thread is a `MateThreadHeader`, then `MessageRow`s (with `MateReport`, `MateApproval` and `MateFile` inside them) and a `MateWorking`; at its foot a `MateQuestion` when something is asked, then `MateStanding` and `MateReply`. Colour is on the word that says the state (`MateState`); the only filled row is the open one.
- The 変更 panel is a `ChangesList` in a `SidebarPanel`.
- `DecisionSheet`, `BoardColumn`, `BoardCard`, `BoardChip`, `ScreenSwitch`, `ActivityBar`, `Titlebar`, `TabGroup` and `SettingsModeBadge` draw parts the app has retired. They stay so the older canvas screens still open; do not start a screen from them.

## Consuming this system

- Namespace `Clair`: the bundle sets `window.Clair`, and every component is `Clair.<Name>` (for example `Clair.Titlebar`, `Clair.Pane`, `Clair.MateQuestion`). The components are React 18 function components that read `window.React` at render time.
- Load order on a Design canvas: `tokens.css`, then `components/bundle.css`, then `components/bundle.js`. React comes from the page.
- A screen is a 1440 × 900 Mac window: `Clair.Wallpaper` with `className="is-screen"` (a flex column of that size). Then lay out the sidebar panel and the panes 8 apart, and the status bar, as described in Building screens.
- An `x-import`'s `style` keeps only `position`, `inset` / `top` / `right` / `bottom` / `left`, `width`, `height`, `z-index` and `transform`; the canvas runtime drops everything else (`flex`, `margin`, `padding`, `display`). So put layout on a plain `div` around it and give the `x-import` `style="width: 100%; height: 100%"` (or absolute coordinates for an overlay). A styled `x-import` is a sized slot, and surfaces (Pane, SidebarPanel, GlassPanel `pane`, DiffView, CodeView, Terminal, Home, NoticePanel, QuickLook, FileColumn, DecisionSheet, Scrim, SettingsInspector) fill it. Without a style it is `display: contents`. Inside a Pane or Quick Look, the code, terminal, diff and home views fill the body. Overlays (palette, menus, sheets, notices) are positioned by the screen, absolutely, where the app puts them. A sized slot stretches a Button to its width. Because `flex-shrink` is dropped too, a fixed-width column in a row that overflows needs a `flex: none` wrapper.
- `from` is reserved on `x-import` (it names a module), so no component prop may be called `from`.
- Light mode applies to the iOS app only. Mac screens are always drawn with the dark theme.
