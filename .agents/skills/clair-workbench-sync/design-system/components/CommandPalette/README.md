# CommandPalette

The centred overlays (commands ⌘⇧P, files ⌘P, symbols ⌘T, branches, languages): a field, a list and two mode tabs.

- From `ClairAppShell.swift` `paletteView`: 560 wide on the palette sheet (`glass-sheet-radius`) over the strong scrim. The field is 32 pt on `chrome-raised` with a `line-hairline` edge, 12 pt in, with the count on the right.
- Rows are 32 pt, `sidebar` 13, `text-secondary`, and `text-primary` when selected. One `surface-active` highlight follows the selection: it glides behind the pointer over `duration-screen`, follows the arrow keys in 70–80 ms, snaps to the top on a new query, and fades when the list empties. File modes show the name, then the path in `text-muted` truncated at the head. Shortcuts are 20 pt key caps with a `line-hairline` edge.
- The list grows to fit up to 420 pt. The footer (32 pt, hairline above) switches between コマンド and ファイルへ移動.
- Props: `query`, `rows` (`{title, detail, path, icon, keys, hint}`), `selected`, `mode` (`commands` or `files`).
