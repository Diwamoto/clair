# NoticePanel

Every recorded notice across Projects, newest first, in a 360 pt column at the window's right edge (⇧⌘H).

- From `ClairAppShell.swift` `noticePanel`: `chrome-raised` with a `line-strong` left rule. The header is 通知 (`title`), 未読 N in `attention`, then すべて既読 and 消去. Rows are NoticeCard content with 10 × 12 padding, separated by `divider` at 50%.
- Empty: 「通知はありません」 in `text-muted`.
- Esc, ⇧⌘H or the bell closes it. It slides in from the right.
- Props: `items` (NoticeCard props), `style`.
