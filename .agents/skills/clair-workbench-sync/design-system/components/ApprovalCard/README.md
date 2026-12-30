# ApprovalCard

An agent asks to run a Clair command that needs your approval, with a countdown.

- From `ClairReviewViews.swift` `ApprovalCard`: 380 pt on `canvas` (plus `wash-soft`) at `radius-card`, with a `line-edge` edge and `shadow-overlay`. The header is 「AI が実行を求めています」 with 「残り N 秒」 in `text-quiet`. The command id and its arguments sit in a mono box on `canvas` with a `line-separator` edge. Then 「リスク …」, in `danger` from destructive up and `text-quiet` otherwise.
- 拒否 (`wash-medium`, Esc) and 許可して実行 (`text-primary` fill with `canvas` text, ⌘Return). Both buttons are 32 pt high.
- Props: `id`, `input` (an object of arguments), `risk`, `destructive`, `seconds`.
