# ChangesList

The 変更 panel's content: the commit box, what the next commit takes, and what it leaves.

- From `ClairReviewViews.swift` `ReviewSidebar` and `CommitBox`. The message field (three lines, `radius-control`), then the panel's one filled button, 「2 件をコミット」, at 40% until something is staged and a message is written.
- Two lists, 「ステージ済み」 and 「変更」, each with its count and − / + for all of it. A file is one `row-control` line: its icon, its name, then the last two folders in `detail` `text-quiet`, so no tree has to be opened. The letter at the end says the kind: U and A `success`, M `attention`, D `danger`. A new file is told by its U, not by a list of its own.
- On hover a file shows undo and + / −. The foot is a `row-large` 「履歴」 row that opens the commit graph.
- Props: `message`, `staged`, `changes` (`{path, badge, selected}`).
