# NoticeCard

One notice in the bottom-right stack: who it is, then Project · agent or terminal · what happened, then what the agent said.

- From `ClairAppShell.swift` `noticeContent` and `noticeStackView`: a 340 pt sheet with 12 pt padding. The 6 pt dot is `attention` while unread, and `danger` for a terminal that exited non-zero (its fact line turns `attention`). The title is `title`; the time and close are `text-muted`. The body is `chrome` in `text-secondary`, at most 3 lines.
- Newest at the bottom, at most four. The rest fold into `NoticeMore` (「ほか N 件 · ⇧⌘H で一覧」). Cards slide in from the right; a drag right of 100 pt dismisses one.
- Clicking a card jumps to its terminal (or opens what the agent posted) and marks it read.
- Props: `title`, `time`, `fact`, `body`, `failed`, `read`, `closable`.
