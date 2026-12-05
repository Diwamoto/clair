# FileColumn

One column of the file browser (ファイルブラウザ): Finder's column view on `canvas`.

- From `ClairFileBrowser.swift`: 260 pt columns split by `line-hairline-faint`. Rows are 26 pt, inset 6, at `radius-control`: the file icon, the name (`sidebar`, truncated in the middle), the short date (tabular, `text-muted`) and a chevron for folders. Selected is `surface-active` with `text-primary`; the folder on the open path is `surface-hover`. Hidden files are `text-muted`.
- Above the columns sits a 26 pt path bar with sort; below, a 22 pt status line. A selected file shows a 240 pt preview column.
- Props: `rows` (`{name, folder, date, selected, trail, hidden}`), `note` (an empty column's note).
