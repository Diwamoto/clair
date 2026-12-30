# SidebarHeading

A section heading in a sidebar panel. It reads brighter than the notes and smaller than the rows; one that folds is as large as a row's title.

- From `ClairSidebar.swift` `SidebarHeading`: `sidebar-heading` (13, 600, tracked 0.6) in `text-quiet`, 16 above and 4 below, text at 16. With `open` it shows a chevron, folds its section and is `label-strong` (14, 600, untracked): at the heading's size the Mate list's 「後で見る」 and 「ほかの agent」 could not be read (owner, 2026-12-23). `count` is the Popover's badge beside the title (a capsule-fill 16 pt pill); the accessory (bulk ＋/−, a refresh) is `detail` 13 in `text-quiet`.
- Props: `title`, `count`, `open` (omit for a heading that doesn't fold), `accessory`.
