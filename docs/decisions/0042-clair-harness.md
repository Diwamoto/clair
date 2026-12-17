---
id: ADR-0042
title: "Clair のターミナルで動く agent すべてに、起動のたびに Clair のハーネスを渡す"
status: accepted
date: 2026-12-06
deciders: [Diwamoto]
related_projects: []
related_issues: []
supersedes: []
superseded_by: []
---

# ADR-0042: Clair のターミナルで動く agent すべてに、起動のたびに Clair のハーネスを渡す

## Context

[ADR-0038](0038-card-agent-as-subordinate.md) の部下の決まりは、看板のカードから `todo.run` で起動した agent にしか届かなかった。
子の agent、手で起動した `claude`、`--resume` で開き直した会話は、判断シートも完了報告の形も知らない。オーナーは 2026-12-06 に、
Clair で動く agent を「世に出ている優秀なハーネスを噛ませた最強の agent」にし、Clair の機能を使い倒させ、足りなければ足させたいと決めた。
ただし既製のプラグインを丸ごと入れるのではなく、チェックリストで部品ごとに選ぶ。

## Decision drivers

- どう起動した agent にも同じ決まりが届くこと。決まりは Clair の版と一緒に更新され、入れ直しが要らないこと
- 上司(オーナー)とのやり取りを判断シートと4行の完了報告に絞ること
- 取り込む部品はオーナーが選び、Clair の決まりに合わせて書き換えること。ローカルの Python / Node に頼らないこと

## Options considered

- 既製のプラグイン(Superpowers、公式プラグイン)をそのまま入れる: 端末で質問を重ねる・worktree を必ず作るなど、Clair の決まりとぶつかる。
- `claude` を Clair 経由で起動する差し込み(PATH の shim): ログインシェルが PATH を並べ替えると効かず、素の `claude` を使いたいときに邪魔になる。
- Claude Code の公式 hooks で渡す(採用): Clair の状態通知と同じ `~/.claude/settings.json` に入れ、Clair のターミナル(`CLAIR_TERMINAL_KEY`)の中だけで効かせる。

## Decision

- **渡し方。** Claude Code の hooks(設定の「連携」の状態通知と一緒に入れる)に2つ足す。
  - `SessionStart`: `clair harness` の出力を会話の文脈に入れる(起動・resume・/clear・compaction のたび)。`clair harness` は GUI が無くても
    動き、Clair に同梱の決まり(`ClairHarness.markdown`)と、オーナーのルール `~/.clair/rules/*.md`(名前順)を出す。
  - `PreToolUse`(`AskUserQuestion`): 端末での質問を拒否し、判断シートで聞くよう理由を返す。2026-12-06 に対話モードの Claude Code 2.1.336 で、
    拒否と理由が agent に届くことを確かめた。
- **カードの無い agent。** `todo.attach title`(AI 可、承認なし、Clair のターミナルからだけ)が呼んだ pane にカードを作って付け、そのパスを返す
  (既に付いていればそれを返す)。付けた pane はそのカードの agent として `ask.post` / `ask.reply` / 報告ができる。付け先は workspace に保存する。
- **ハーネスの中身。** オーナーがチェックリストで選んだものだけを、Clair の決まりに書き換えて入れる。
  - 上司とのやり取り: 聞くのは判断シートだけ。着手前に意図を掘る(Superpowers brainstorming の質問を判断シートに、モックを選択肢の実際の見た目に置き換え)。
    途中の返答は1〜2行、完了は4行(結果・確認・成果物・未了)。
  - 進め方(Superpowers、MIT): 証拠を出してから完了と言う(verification-before-completion)、原因を突き止めてから直す(systematic-debugging)、
    ロジックの変更は失敗するテストを先に書く(test-driven-development を分岐・計算などに限って緩めた形)、大きい仕事は計画を書いて手順ごとに
    新しい subagent で進める(writing-plans・subagent-driven-development。計画はカードのフォルダの `plan.md`)、独立した作業は Clair の子の
    ペインで並列に任せる(dispatching-parallel-agents)、レビューの頼み方と受け方(requesting / receiving-code-review)。
  - レビュー: 完了前のレビューは agent が規模で決める(軽微なら無し)。観点に握りつぶしたエラーを含める(公式 pr-review-toolkit の
    silent-failure-hunter、Apache-2.0)。
  - 確かめる: 報告の前にテストを流して「確認」に書く。PR を上げたら CI を確かめる。
  - git: 今のブランチ(main でよい)に commit する。branch・PR は指示されたときだけ、push は頼まれたときだけ(2026-12-17 改、ADR-0038 追記)。force push はしない。worktree は指示されたときだけ作る。権限の確認はリポジトリの設定と Claude の自動モードに任せ、
    ハーネスでは足さない。
  - 道具: ローカルで Python と Node は使わない(版の管理の手間)。小さい道具はシェルか Go、要るなら Docker。上司に見せる道具は単体の HTML。
    ライブラリの資料は Context7 の公開 API を curl で引く(インストール不要)。
  - 記録: 前の仕事はカードと `decisions.md` / `plan.md` を grep して読む(会話の記憶の仕組みは足さない)。上司が決めたことは CLAUDE.md ではなく
    `~/.clair/rules/` に1ルール1ファイルで書き、次の起動から全 agent に渡る。
  - Clair を育てる: 足りない機能は「Clair への要望」カードを起こす。Clair の skill とハーネスは agent が直して commit してよい(PR・push は頼まれたときだけ)。
- 取り込まなかった部品: 公式 code-review の4並列ルール、テストの抜け・型の設計の専用レビュー(TDD と ponytail で足りる)、feature-dev の subagent、
  編集ごとの危ない書き方の検出と毎ターンの LLM 安全レビュー(Python が要る)、ralph-loop、commit コマンド、claude-mem、LSP、
  終わったら統合の仕方を聞く・worktree を必ず作る。
- `clair-card` は進め方をハーネスに任せ、カード固有の手順(判断シートの書き方、報告)を持つ。

## Consequences

- hooks を入れ直すまで、既存の利用者にはハーネスが届かない(設定の「連携」は入れ直しが要ると示す)。古い `clair` コマンドでは
  `clair harness` が無く、SessionStart はエラーの1行を出すだけになる。
- ハーネスは Claude Code だけ。Codex・Gemini CLI・OpenCode は「あとで」。チャットのペインは `chat:<session>` を呼び出し元として
  判断シートを使い、チャット用の決まり(自律と完了報告の決まりを外したもの)を受け取る。
- 4項目の完了報告は `todo.update` の `note` / `checked` / `output` / `pending` として受け取り、看板のカードに欄で出す。PR は Clair が `gh pr view` で読み、CI の状態をカードの `ci` に書く(ユーザーの `gh` が無い・未ログインなら読まない)。テストを Clair 自身が流す仕組みは作らない(2026-12-06 オーナー決定): PR のある仕事は CI が Clair 側の裏取りになり、PR の無い仕事は agent の「確認」に任せる。
- worktree は必須にしない。作った agent がカードの `worktree` に記録し、Clair が PR のマージ・クローズを読んだら `git worktree remove` と
  `git branch -d`(どちらも force なし)で消して、その Project を閉じる。git が断ったもの(変更が残る、squash マージのブランチ)と
  カードの無い worktree は、同梱の skill `clair-sweep` が同じ条件で掃除し、迷うものは判断シートで聞く。commit・PR のコマンドは足さない。
- 「あとで」: 書いたコードを簡単にする見直し(ponytail で足りるかを見る)、振る舞いを hook のルールにする(hookify)。
- `todo.attach` の付け先は workspace に保存し、pane を閉じると外す。
- 2026-12-06 追記: hooks と skill の渡し方は [ADR-0043](0043-claude-code-plugin.md) の Claude Code plugin に移った(入れ直しは要らない)。
