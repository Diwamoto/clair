# FileIcon

The icon for a file name, from the one table every file row uses (`FileIcon.swift`).

- Copied from `packages/ClairDesignSystem/FileIcon.swift` and `SimpleIcons.swift`. A language shows its Simple Icons mark (CC0, the copy the app ships, drawn 1.4× the point size), and anything else shows a glyph. It is monochrome, in the caller's ink.
- Props: `path` (the file name or path), `size` (default 11), `ink` (a CSS colour; default `currentColor`), `folder` / `open` for a folder row.
- Used by tabs, explorer rows, search results, quick open and review rows. Never tint it by language.
