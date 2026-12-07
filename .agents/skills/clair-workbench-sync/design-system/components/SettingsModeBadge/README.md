# SettingsModeBadge

The "you are in settings" cue (ADR-0040 追記 2026-12-07): the workbench is not dimmed, so this says the mode.

- From `ClairSettingsViews.swift` `SettingsModeBadge`, placed by `ClairAppShell.swift` at the top centre of the workbench (left of the inspector), 10 pt under the inspector's top edge.
- A 34 pt glass capsule (`glass-sheet-fill`, `glass-edge`, `shadow-overlay`): a 13 pt `gearshape` in `group-blue`, 「設定中」 (`chrome-strong`, `text-primary`), 「変更はすぐ作業画面に反映されます」 (`chrome`, `text-muted`) and 「Esc で閉じる」 in a `glass-capsule-fill` key capsule (`text-tertiary`).
- Motion: drops in from the top over `duration-overlay`, then the gear turns half a turn once (0.6 s). Reduce motion: still. Not pressable.
- Props: `style`.
