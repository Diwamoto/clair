---
id: ADR-0035
title: "Claude Code のチャットビュー: 利用者自身の claude を stream-json で動かす第二の画面"
status: accepted
date: 2026-12-01
deciders: [Diwamoto]
related_projects: []
related_issues: []
supersedes: []
superseded_by: []
---

# ADR-0035: Claude Code のチャットビュー

## Context

競合する IDE は agent との会話をチャットとして出しており、Clair は Claude Code を raw terminal でしか使えない
(spec 原則 3)。オーナーは 2026-12-01 に、terminal を正本のまま、同じ会話を開く任意のチャットビューを足すと決めた。

認証・課金の前提(2026-12-01 時点の確認。Clair を他人へ配布する前に再確認が要る):

- Anthropic の legal ページは、エンドユーザーが自分のサブスクリプションで改変されていない Claude Code の
  バイナリへサインインして使うことを許している。Clair が資格情報を読む・保存する・中継することは許されない前提で作る。
- Help Center は `claude -p`(headless)の利用がサブスクリプションの利用枠から引かれると説明している。

実機確認(Claude Code 2.1.327、`claude --help` と `@anthropic-ai/claude-agent-sdk` の型定義):
`claude -p --input-format stream-json --output-format stream-json --verbose --include-partial-messages
--permission-prompt-tool stdio` は、stdin の 1 行 1 JSON のユーザー発言を受け、stdout に system / stream_event /
assistant / user(tool_result)/ result と、権限確認の `control_request`(`can_use_tool`)を出す。`control_response`
で答え、`control_request` の `interrupt` で中断する。`--session-id <uuid>` で会話の id を決められ、`--resume <id>`
で同じ id のまま続く。

## Decision drivers

- 資格情報に触れない。login は Claude Code 自身のまま。
- terminal が正本であり続ける(原則 3)。チャットは同じ会話の第二の画面で、片方が壊れても他方で続けられる。
- 権限確認を自動で通さない(原則 8、spec §9)。
- 小さい差分。Clair が agent の対話を再実装しない。

## Options considered

### Option A: Anthropic API を Clair から直接呼ぶ

- Advantages: プロトコルを自分で決められる。
- Disadvantages: API キーや OAuth トークンを Clair が扱うことになり、サブスクリプションの利用条件にも反する。
- Evidence: 上記の legal ページの条件。

### Option B: 利用者自身の `claude` を headless stream-json で動かす(採用)

- Advantages: 資格情報は claude の中に留まる。tool 実行・権限・hooks・JSONL は本物の Claude Code のまま。
  同じ JSONL を terminal(`claude --resume`)と共有できる。
- Disadvantages: TUI だけの機能は使えない。stream-json の形は Claude Code の版で変わり得る。

### Option C: terminal の画面を読んでチャットに見せる

- Advantages: 追加の process が要らない。
- Disadvantages: 原則 3 が禁じる screen scraping。

## Decision

Option B。

- チャットタブは `claude-chat:<session id>`。1 タブにつき 1 process。`claude` は agent profile と同じく利用者の
  login shell(`-l -i`)経由で `exec` し、Project root を cwd にする。固定の引数と検証済みの session id だけが
  shell 行に入る。新規は `--session-id <uuid>`、再開は `--resume <id>`。
- process は GUI の所有で、daemon の PTY session とは違う(ponytail)。タブを閉じるか Clair を終了すると終わる。
  会話は Claude 自身の JSONL に残り、terminal の `claude --resume <id>` かチャットの再開で続く。
  再起動後の復元タブには process が無く、「チャットを再開」を押すと `--resume` で起動する。
- 権限確認(`can_use_tool`)はチャット内のカードに出し、許可 / 拒否のボタンだけが `control_response` を返す。
  提案(permission suggestions)のうち「常に許可」に使うのは `addRules` と `addDirectories` を destination
  `session` に書き換えたものだけで、モード変更の提案(`setMode`)は採らない。
- 起動の入口(launch メニューの「チャットで起動」、Claude 履歴タブの「チャットで再開」、focus 中の Claude
  terminal の session id が hooks で分かっているときの「チャットで開く」)は 1 つの command `agent.chat`
  (external、`aiAvailable` ではない)を通り、`agent.launch` と同じ承認境界に従う。
- 1 つの会話に 2 つの process が書かないようにする。「チャットで開く」は terminal がまだその会話で動いている可能性がある
  ので、`--resume <id> --fork-session --session-id <新しい id>` で分岐させて開く(2026-12-01 レビューで追加。
  `--session-id` と `--resume` の併用には `--fork-session` が要ることを claude 2.1.327 で確認)。「ターミナルで開く」は
  先にチャットの process を終えてから `--resume` する。
- Clair の IDE 連携の環境変数(`CLAUDE_CODE_SSE_PORT` など)はチャットの process に渡さない。編集提案が diff
  タブ経由でも承認できる第二の経路をカードの横に作らないため。
- チャットで使えないもの(TUI 専用の操作): `/model` と `/resume` のピッカー、Shift+Tab のモード切替、
  Esc Esc の巻き戻し、`@` のファイル補完、ステータスライン、mod の UI。スラッシュコマンドはテキストとして送る。

## Consequences

- チャットは terminal より機能が遅れる。新しい TUI 機能は、stream-json が対応するまで terminal でだけ使える。
  stream-json の形が変わると、チャットだけが壊れる(terminal は無影響)。
- Clair は stream-json の入出力を読むので、agent の対話の一部を知るが、保存はしない(本文は Claude の JSONL のみ)。
- 入力待ちはチャットのタブとボードの「入力待ち」ありの表示(titlebar の切り替えボタン)に出る。ボードの
  カード・⌥⌘Y / ⌥⌘N・通知は pane の状態報告に結びついており、チャットはまだ結びつけていない。
- Clair を他人へ配布する場合は、上記の利用条件を再確認する。
