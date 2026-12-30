# CommandPalette

The centred overlays (commands ⌘⇧P, files ⌘P, symbols ⌘T, branches, languages, repositories): a field, a list and two mode chips.

- From `ClairAppShell.swift` `paletteView`: 560 wide on the palette sheet (`radius-panel`) over the strong scrim. The field is a 32 pt well (`glass-well-fill`, no edge), 8 in; empty, the command list says 「コマンドを探す」 and the other lists say nothing. No count of what it found.
- Rows are 32 pt, `label`, `text-primary`. A command has one name, in Japanese; its English title and its `clair` name still match what is typed, and the latter (`slug`, `mono`) shows on the selected row alone. The shortcut is plain `detail` text in a 48 column at the end, not key caps.
- File modes show the name, then the path in `text-quiet` truncated at the head. A picker (repositories, branches) has the name, its `detail` beside it and a `hint` at the end.
- One `wash-medium` highlight follows the selection: it glides behind the pointer over `duration-screen`, follows the arrow keys in 70–80 ms, snaps to the top on a new query, and fades when the list empties.
- The list grows to fit up to 420 pt. Under it, two 24 pt chips switch between コマンド and ファイルへ移動, with no rule above; a picker lights neither.
- Props: `query`, `rows` (`{title, slug, keys}` for a command, `{path}` for a file, `{title, detail, icon, hint}` for a picker), `selected`, `mode` (`commands`, `files`, or a picker such as `repositories`).
