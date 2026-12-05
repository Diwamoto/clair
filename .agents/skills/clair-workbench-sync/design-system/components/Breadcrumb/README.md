# Breadcrumb

The 24 pt path row over an editor. Editor panes have no pane header; this row takes its place.

- From `ClairEditorPane.swift` `breadcrumb`: on `canvas`, 12 pt sides. Directories are `chrome` in `text-muted`, the file name `chrome-strong` in `text-secondary`, joined by a muted ›. Hover washes the path; a click copies the relative path and confirms with 「パスをコピーしました」.
- A split shows a close button (⌘W). A CSV or TSV file adds the table editor button.
- Props: `path`, `closable`.
