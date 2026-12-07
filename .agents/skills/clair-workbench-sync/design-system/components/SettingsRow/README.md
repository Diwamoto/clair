# SettingsRow

One setting: what it is, a note when needed, and one control.

- From `ClairSettingsViews.swift` `SettingsRow`: at least 36 tall with 4 pt above and below and a `glass-guide` rule on top. The title is `sidebar` in `text-primary`; the note is `chrome` in `text-muted` and wraps at the inspector's width.
- The control sits on the right: `Switch`, `Segmented` (three options at most), a menu for four or more, or `SettingsField`. A control that would leave the label under 150 pt (a three-option segmented with long labels) wraps under the label instead (Swift `ViewThatFits`, CSS `flex-wrap`). A row that changes what you see (editor, terminal, panes) outlines that part of the workbench in a 2 pt `group-blue` ring while the pointer is on it, so the live screen is the preview.
- Props: `title`, `note`, `children` (the control).
