# ReviewComment

Review comments inline under a line of code, in the code review pane (people and agents comment there; `review_comment`).

- From `ClairCodeReviewView.swift`. A thread is a `chrome-raised` card at `radius-card`, at most 520 wide and 28 pt in, holding its comments in `text-secondary` and 解決する. A selected line shows 「+ コメント」 (22 pt, `chrome-raised`, `radius-control`). The composer is a 360 pt field with 追加 and キャンセル.
- Comments whose line has changed are listed above the code as 「行が変更されたため位置を特定できないコメント」.
- Props: `kind` (`thread`, `add`, `compose`), `comments`, `draft`.
