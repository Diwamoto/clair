# SidebarHeading

A section heading in a sidebar panel. It reads brighter than the notes and smaller than the rows.

- From `ClairSidebar.swift` `SidebarHeading`: `sidebar-heading` (10, 600, tracked 0.6) in `text-secondary`, 14 above and 4 below, text at 16. With `open` it shows a chevron and folds its section. `count` is the Popover's badge beside the title (a capsule-fill 16 pt pill); the accessory (bulk ＋/−, a refresh) is `chrome` 12 in `text-muted`.
- Props: `title`, `count`, `open` (omit for a heading that doesn't fold), `accessory`.
