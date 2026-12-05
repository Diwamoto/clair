# IconButton

A 32 pt circle with one glyph: the titlebar's palette, settings and fold buttons (`titlebarAction`).

- From `ClairAppShell.swift` `titlebarAction`. At rest it is `glass-capsule-fill` with a `text-muted` glyph. `on` turns it `glass-capsule-selected` with a `chrome-ink` glyph.
- Props: `icon`, `label` (required: it is the accessible name and the tooltip), `on`, `size`. `className="is-bare"` draws the bare `+` of 「フォルダを開く」.
