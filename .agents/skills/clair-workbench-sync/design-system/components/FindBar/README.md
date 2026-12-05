# FindBar

Find (and replace) in the focused editor or terminal, 8 pt in from the pane's top-right corner.

- From `ClairFindBar.swift` `FindPanel`: `chrome-raised` at `radius-card` with a `line-strong` edge and 6 pt padding. Inputs are 200 × 26 on `canvas` at `radius-control`, with a `line-ring` edge when focused. The Aa and .* toggles are mono 600, `surface-active` with `text-primary` when on. The count (「3 / 12」) is tabular, in `text-tertiary`. Then ↑ ↓ × in `text-secondary`.
- The editor adds the replace row (置換 / すべて置換) under a chevron. The terminal has no options or replace.
- Return finds next and ⇧Return the previous. Esc closes.
- Props: `query`, `status`, `caseSensitive`, `regex`, `options` (false hides the toggles), `replace` (shows the chevron), `replaceOpen`.
