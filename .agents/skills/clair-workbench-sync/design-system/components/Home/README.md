# Home

What an editor pane shows with nothing open: the app mark and the shortcuts to start from.

- From `ClairEditorPane.swift` `HomeView`, on `canvas`. The mark is the app icon's four rounded squares at 88 pt, in its own three blues; it is the brand mark, not a token colour. Below it, each shortcut row has the title right-aligned at 150 in `text-secondary` and the keys at 60 in `text-tertiary`. A row runs its command when clicked.
- Props: `rows` (`[title, keys]`), `style`.
