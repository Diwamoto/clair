# Segmented

A choice among a few closed values. A capsule thumb glides in a capsule track; selection is lightness only.

- From `ClairSettingsViews.swift` `SettingsSegmented`: track `wash-soft` with 4 pt padding, items 24 high with 12 pt sides, and the thumb `wash-medium`. Text is `label` 14 in `text-quiet`, and `label-strong` in `text-primary` when on.
- Props: `options`, `value`, `onChange` (omit it to let the preview hold its own state), `label`.
- Use for 2–4 values. Two states that read as on/off are a `Switch`.
