# EditorPopup

The popups the editor opens at the caret: completion, hover, signature help, code actions and rename.

- From `ClairCompletion.swift` `CompletionList` and `ClairLanguageFeatures.swift` `LanguagePopupView`. Each sits on `chrome-raised` at `radius-card` with a `line-strong` edge.
- Lists (completion, actions) have 22 pt rows in 4 pt padding, with the selection `surface-active` at `radius-control` and `text-primary`. Completion labels are mono; the detail is `text-muted`. Actions show a wrench (quick fix) or bulb glyph, and the last row is 「Agent で直す」 when an agent can take it.
- Hover is mono `text-secondary` with code fences dropped, up to 480 × 260. Signature help shows the active parameter in `text-primary` 600 and up to four lines of docs in `text-muted`. Rename is a 280 × 32 mono field.
- Props: `kind`, `items` (`{label, detail, icon}`), `selected`, `text` (hover), `head` / `param` / `tail` / `doc` (signature), `value` (rename).
