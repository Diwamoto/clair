# BoardColumn

One column of the board: a mono head with its count over a well of cards.

- From `ClairConciergeViews.swift` `TodoBoardView`: the head is 22 pt (`sidebar-micro` mono in `text-tertiary`, the count in `text-muted`). Cards sit 6 apart in 6 pt padding on `wash-soft` at `radius-overlay`.
- Columns: Inbox, 実行中, 判断待ち, 完了, 未完了, then その他のエージェント for agents with no card.
- The well fills the column's height, empty or not; give the column a height (or stretch it) on a screen.
- Props: `title`, `count` (defaults to the number of cards), `width` (default 260), `children` (BoardCard).
