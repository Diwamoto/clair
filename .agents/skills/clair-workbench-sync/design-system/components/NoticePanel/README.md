# NoticePanel

Every recorded notice across Projects, newest first, in a 360 pt glass panel at the window's right edge (⇧⌘H).

- From `ClairAppShell.swift` `noticePanel`: a `SidebarPanel` (`glassPanel()`). The head is `SidebarPanelHead`: the bell tile, 通知, the unread count as a badge, then すべて既読 (`checkmark.circle`) and 消去 (`trash`) as icon buttons, `text-muted` when there is nothing to do. Rows are NoticeCard content, 8 × 10 padding on the sidebar's 8 pt inset, with the hover wash.
- Empty: a `SidebarState` (`bell.slash`, 「通知はありません」).
- Esc, ⇧⌘H or the bell closes it. It slides in from the right.
- Props: `items` (NoticeCard props), `style`.
