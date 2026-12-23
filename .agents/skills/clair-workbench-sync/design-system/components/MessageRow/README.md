# MessageRow

One message in a Mate channel or thread. Proposal for the messaging screen that replaces the board (channel = Project, thread = one request = one card = one agent session); no Swift view yet.

- A 36 + 12 grid: the MateAvatar, then the head (author in `chat-detail-strong`, a 「Mate」 tag for the Project's Mate, the time in `chat-note` `text-muted`) and the text in the chat type (`chat`, 16 / 1.6, `text-primary`). 8 × 12 padding at `radius-card`; hover `wash-selected`, the open thread `glass-card-selected`.
- **140 characters.** A message holds at most 140 characters, paths and code included. If a longer one arrives, the row shows the first 140 and 「続きを表示」; it never asks another model to summarise it. What does not fit goes into a file attached to the thread.
- The thread line (in a channel): a hairline `wash-soft` button with the MateState, 「N 件の返信」 in `text-primary` 600 and the latest line in `text-tertiary`. Clicking it opens the thread on the right.
- The completion report: 結果・確認・成果物・未了 (+ PR with its CI) in the board card's inset box (ADR-0042), all four within the 140. Actions under it are normal capsule Buttons: 「diff を見る」, 「ターミナルで開く」.
- Files: an HTML (looked at) or Markdown (read) attachment from the card's folder as a `line-strong` card with a tile, the title and the kind · gist, and 「開く」.
- `children`: placed under the text, for a DecisionSheet inside a thread.
- On iPhone the list shows threads, not messages: `compact`, the thread's title as `author`, `tag=""` and the state in the head.
- Props: `author` (omit for a continuation), `mate`, `tag` (the label after the author; 「Mate」 by default for a Mate, `""` hides it), `project`, `color`, `time`, `text`, `state`, `thread` (`{state, elapsed, replies, last}`), `report` (`{result, checked, output, pending, pr, ci}`), `files` (`{kind, title, note}`), `actions`, `selected`, `compact` (28 avatar, for iPhone).
