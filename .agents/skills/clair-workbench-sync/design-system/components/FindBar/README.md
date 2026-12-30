# FindBar

Find (and replace) in the focused editor or terminal, 8 pt in from the pane's top-right corner.

- From `ClairFindBar.swift` `FindPanel`: `chrome-raised` at `radius-card` with a `line-edge` edge and 8 pt padding. Inputs are 200 × 24 on `canvas` at `radius-control`, with a `line-focus` edge when focused. The Aa and .* toggles are mono 600, `wash-medium` with `text-primary` when on. The count (「3 / 12」) is tabular, in `text-quiet`. Then ↑ ↓ × in `text-primary`.
- The editor adds the replace row (置換 / すべて置換) under a chevron. The terminal has no options or replace.
- Return finds next and ⇧Return the previous. Esc closes.
- Props: `query`, `status`, `caseSensitive`, `regex`, `options` (false hides the toggles), `replace` (shows the chevron), `replaceOpen`.
