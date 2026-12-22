---
id: ADR-0036
title: "チャットを独立したペインにし、会話一覧をエージェント パネルにまとめる"
status: accepted
date: 2026-12-04
deciders: [Diwamoto]
related_projects: []
related_issues: []
supersedes: []
superseded_by: []
---

# ADR-0036: チャットを独立したペインにし、会話一覧をエージェント パネルにまとめる

## Context

[ADR-0035](0035-claude-chat-view.md) の Claude Code チャットビュー(v0.64.0)は、左端のエディタにファイルと並ぶタブとして
開き、見た目は履歴チャットを流用した。オーナーは 2026-12-03〜04 に、チャットを Clair の伸びを左右する画面として作り直すと決めた。
探索用キャンバスで Web のチャット UI を参考に 20 案を比べ、次を選んだ:

- 画面は「一点集中」(1 本の読み物の列、最後の返答の下に今の状態の 1 行、下に入力欄。2026-12-05 に上の状態の島から移した)。ダークだけ。
- チャットは複数を同時に開く前提で、エディタのタブではなく terminal と同じ独立したペインにする。
- 会話一覧は新しい引き出しを作らず、既存のエージェント パネル(spec §8 の Agents 一覧)に統合する。
- 状態の色は Clair の `attention` / `success` / `danger`、主ボタンは白、チャットの地は `#23272e`(エディタの `canvas` より一段暗い)。
- 入力欄の下にモード・モデルと effort・文脈を常に出す。新しいチャットは送る前に Project と作業場所を選べる。

正の図は Design canvas の「チャット(刷新)」の板(`ChatPanes`・`ChatEditor`・`ChatGrid`・`ChatRows`・`ChatComposer`・
`ChatWhere`・`ChatNew` / `ChatWorking` / `ChatDone` / `ChatError` / `ChatLong`)。

実機確認(Claude Code 2.1.336 のバイナリ): stream-json の control request に `set_permission_mode`・`set_model`・
`get_context_usage`(`detail: "summary"` は直近の応答の usage から答える)・`apply_flag_settings`(flag settings への
浅いマージ。`effortLevel` を含む)がある。起動引数は `--permission-mode`(`manual` / `acceptEdits` / `auto` / `plan` /
`dontAsk` / `bypassPermissions`)・`--model`・`--effort`(`low` / `medium` / `high` / `xhigh` / `max`)。

## Decision drivers

- 同時に複数の会話を見張れること(分割して並べる、どれが自分を待っているか一目で分かる)。
- 一覧を 2 か所に作らない。terminal の agent とチャットを同じ一覧で扱う。
- ADR-0035 の境界(資格情報に触れない、権限確認を自動で通さない、`agent.chat` の承認境界)を変えない。
- 小さい差分。stream-json と既存のペイン・Project・worktree の仕組みを使い、新しい保存形式を作らない。

## Options considered

### Option A: チャットをエディタのタブのままにする(ADR-0035 のまま)

- Advantages: 変更が要らない。
- Disadvantages: 2 つの会話を並べるにはエディタを分割する必要があり、ファイルと会話のタブが混ざる。状態はタブの点でしか分からない。

### Option B: チャットを独立したペインにし、一覧をエージェント パネルにまとめる(採用)

- Advantages: terminal と同じ操作(分割・⌘W・フォーカス移動)で並べられる。パネルの行が状態を 2 行で示し、terminal の agent と同列に並ぶ。
- Disadvantages: ペインの種類が 1 つ増える。チャットのタブの復元や ⌘⇧T の扱いをペインに合わせて作り直す。

### Option C: チャット専用の画面(引き出し付きの全画面)を作る

- Advantages: Web のチャットアプリに近い見た目にしやすい。
- Disadvantages: 一覧が Agents パネルと二重になり、エディタや terminal と並べられない。

## Decision

Option B。ADR-0035 の起動方式(`claude -p` の stream-json、1 つにつき 1 process、`--resume` / `--fork-session`)、
承認境界(`agent.chat` は external・AI 不可)、権限カード、IDE 連携の環境変数を渡さないことは変えない。変えるのは次の点:

- **置き場所**: チャットは terminal と同じ独立したペイン(Project のタブグループに入るカプセルのタブ)。1 ペインにつき 1 process。
  ペインを閉じるか Clair を終了すると process が終わる。分割・⌘W・フォーカス移動は他のペインと同じ(閉じたチャットは ⌘⇧T で同じ会話のペインとして開き直し、利用者の ⌘⇧T ならそのまま再開する。2026-12-05 オーナー依頼で改訂。agent の `tab.reopenClosed` はペインだけを戻し、再開はペインの開始ボタン)。
- **新しいチャット**: ⌃⌘N(`agent.chat`)。エージェント パネルの見出しの「＋ チャット」と、Project の見出しにホバーした ＋ からも開く。
- **一覧**: エージェント パネルの行を 2 行にする。左に provider のアイコン(`ProviderBrandIcon`)、右下の点で状態、
  1 行目は題、2 行目は「いま何をしているか / 何を待っているか」、右に経過時間。状態は あなた待ち(`attention`)/ 作業中(`success`)/
  完了・未読(白い点。ペインを開くと既読)/ 止まった(`danger`)/ 待機。チャットと terminal の agent を同じ Project の下に並べ、
  terminal のものは 2 行目の頭に「ターミナル」と出す。クリックでそのペインへ、⌘クリックで右に分割して開く。
  あなた待ちの数は status bar の「あなた待ち N」に出し、⌥⇥ で次のあなた待ちへ移る。
- **入力欄の一列**: 入力欄の下に、添付・モード・文脈・モデルと effort・送信 / 停止を常に出す。
  - モードは 毎回聞く(`manual`)/ 編集は任せる(`acceptEdits`)/ 自動(`auto`)/ 計画だけ(`plan`)の 4 つ。⇧⇥ でこの順に回す。
    起動時は `--permission-mode`、途中は `set_permission_mode` で変える。利用者が自分で選んだときだけ変え、
    権限確認の提案に含まれる `setMode` は今までどおり採らない。`bypassPermissions` と `dontAsk` は出さない。
  - モデルは `set_model`、effort は `apply_flag_settings` の `effortLevel`(起動時は `--model` / `--effort`)。作業中に変えると次の依頼から効く。
  - 文脈は応答のたびに `get_context_usage`(`summary`)で取り、割合を輪で示す。80% 以上で `attention`。押すと内訳と「今すぐ要約する」(`/compact` を送る)。
  - 新しいチャットも再開したチャットも、直前に使ったモード・モデル・effort で起動する(Claude Code は過去の会話の effort を返さない)。
- **添付**: 画像は ⌘V・ドラッグ・＋ から image content block で送る(PNG / JPEG / GIF / WebP。TIFF は PNG に変換)。
  ファイルとフォルダ(Finder のコピーやドラッグ)は中身を送らず `@<絶対パス>` として本文に添え、Claude Code 自身に読ませる。
  エディタの選択行は「選択中 L–M」として添付の候補に出す。
- **開く場所**: 新しいチャットは送る前に Project(開いている Project / Project なし = `~/Projects` / フォルダを選ぶ)と作業場所
  (Project のルート / 新しい managed worktree / 既存の worktree)を選べる。既定は ⌃⌘N を押したときにフォーカスしていた
  ペインの Project のルート。最初の依頼を送ると、その場所を cwd に起動するので固定される。worktree は spec §8 の managed worktree を
  使い、新しい worktree は送った時点で作る(枝の名前は最初の依頼から案を出し、利用者が直せる)。場所はペインの右上に出す。
  再開は Claude Code が会話に記録した `cwd` で開く(Clair は場所を別に保存しない)。その場所が消えていれば Project のルートで開くか聞く。
- **終わったら送る**: 作業中に送った依頼は Clair が持ち、ターンが終わってから次の依頼として送る。止めると入力欄に戻す
  (Claude Code の入力に先に流すと、取り消せず、依頼の吹き出しも実際に読まれる時点とずれる)。
- **見た目**: 地は `#23272e`、状態色と主ボタンは上記。TUI 専用の操作のうち、モデルの選択・モード切替・文脈の表示はチャットでも使える。

## Rationale

並べて見張るという要求は、ペインにすれば既存の分割の仕組みでそのまま満たせる。一覧をパネルに寄せると terminal の agent と
チャットの両方を 1 か所で見られ、二重の一覧を作らずに済む。モード・モデル・effort は Claude Code 自身の control request で
変えるので、Clair が権限や設定を解釈しない(ADR-0035 の境界のまま)。

> 追記(2026-12-22): エージェント パネルは [ADR-0045](0045-one-screen.md) の段階 2 でサイドバーの Mate パネルに置き換えた。チャットのペインの決定はそのまま有効。

## Consequences

### Positive

- 複数の会話を terminal と同じ操作で並べ、状態をパネルと status bar で一覧できる。
- TUI でしか使えなかったモード・モデル・文脈がチャットでも使える。

### Negative

- ペインの種類が増え、復元とセッションの保存をチャットのペインにも対応させる必要がある。
- 使う control request が増え、stream-json の形が変わるとチャットだけが壊れる範囲が広がる(terminal は無影響)。
- 自動モードでは、何を聞かずに通すかを Claude Code 自身が判断する。Clair は利用者がそのモードを選んだときだけ使う。

## Validation

- 2 つ以上のチャットを並べ、片方が権限確認を出したとき、パネルの行・タブの点・status bar の数が同時に変わる。
- モード・モデル・effort を変えた次の依頼の `system/init` や応答が、選んだ値になっている。
- ファイルを添付した依頼で、Claude Code がそのパスを Read する。

## Revisit conditions

- stream-json から `set_permission_mode` / `set_model` / `get_context_usage` / `apply_flag_settings` が消えるか形が変わったとき。
- Codex / OpenCode にも同等の headless な対話モードが揃い、チャットのペインを他の provider へ広げるとき。

## References

- [ADR-0035](0035-claude-chat-view.md)、[ADR-0024](0024-agent-reported-state.md)
- Design canvas「Clair UI」の「チャット(刷新)」の板
