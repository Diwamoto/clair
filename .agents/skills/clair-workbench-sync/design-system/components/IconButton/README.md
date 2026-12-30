# IconButton

A 32 pt circle with one glyph: the titlebar's palette, settings and fold buttons (`titlebarAction`).

- From `ClairAppShell.swift` `titlebarAction`. At rest it is `wash-soft` with a `text-quiet` glyph. `on` turns it `wash-strong` with a `text-primary` glyph.
- Props: `icon`, `label` (required: it is the accessible name and the tooltip), `on`, `size`. `className="is-bare"` draws the bare `+` of 「フォルダを開く」.
