# SettingsModeBadge

The "you are in settings" cue (ADR-0040 追記 2026-12-07): the workbench is not dimmed, so this says the mode.

- From `ClairSettingsViews.swift` `SettingsModeBadge`, placed by `ClairAppShell.swift` at the top centre of the workbench (left of the inspector), 10 pt under the inspector's top edge.
- A 32 pt glass capsule (`glass-sheet-fill`, `line-edge`, `shadow-overlay`): a 13 pt `gearshape` in `group-blue`, 「設定中」 (`detail-strong`, `text-primary`), 「変更はすぐ作業画面に反映されます」 (`detail`, `text-quiet`) and 「Esc で閉じる」 in a `wash-soft` key capsule (`text-quiet`).
- Motion: drops in from the top over `duration-overlay`, then the gear turns half a turn once (0.6 s). Reduce motion: still. Not pressable.
- Props: `style`.
