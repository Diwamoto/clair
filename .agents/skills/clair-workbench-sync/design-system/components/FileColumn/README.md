# FileColumn

One column of the file browser (ファイルブラウザ): Finder's column view on `canvas`.

- From `ClairFileBrowser.swift`: 260 pt columns split by `line-separator`. Rows are 24 pt, inset 8, at `radius-control`: the file icon, the name (`label`, truncated in the middle), the short date (tabular, `text-quiet`) and a chevron for folders. Selected is `wash-medium` with `text-primary`; the folder on the open path is `wash-soft`. Hidden files are `text-quiet`.
- Above the columns sits a 26 pt path bar with sort; below, a 22 pt status line. A selected file shows a 240 pt preview column.
- Props: `rows` (`{name, folder, date, selected, trail, hidden}`), `note` (an empty column's note).
