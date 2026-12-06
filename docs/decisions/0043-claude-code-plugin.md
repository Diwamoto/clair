---
id: ADR-0043
title: "Claude Code には MCP・skill・hooks を1つの plugin で渡し、MCP の説明文に Clair の操作の早見表を載せる"
status: accepted
date: 2026-12-06
deciders: [Diwamoto]
related_projects: []
related_issues: []
supersedes: []
superseded_by: []
---

# ADR-0043: Claude Code には MCP・skill・hooks を1つの plugin で渡し、MCP の説明文に Clair の操作の早見表を載せる

## Context

Clair は Claude Code に3つを別々に入れていた。MCP server は利用者が `claude mcp add` で登録し、skill は設定で `~/.claude/skills` に
写し、hooks(状態の報告と [ADR-0042](0042-clair-harness.md) のハーネス)は `~/.claude/settings.json` に書いた。Clair を更新するたびに
skill と hooks の入れ直しが要った。オーナーは 2026-12-06 に、agent が毎回 Clair の使い方を探していると感じ、plugin にして MCP のように
使えるほうがよいと提案した。

調べると、探していた原因は入れ方ではなかった。Clair の MCP ツールは約75個あり、Claude Code は名前だけを読み込んで、使うたびに検索で
中身を取ってくる。ハーネスにはカードの報告と判断シートの書き方しか無く、ほかの操作は `clair help` で引くしかなかった。MCP server は
`initialize` で説明文(`instructions`)を返せて、Claude Code はそれを最初から文脈に入れるが、Clair は何も返していなかった。

## Decision drivers

- agent が Clair の使い方を調べずに、よく使う操作をすぐ使えること
- 入れるのは1回で、Clair の更新と一緒に中身が新しくなること
- 前に1つずつ入れたものと二重にならないこと。利用者の hooks・skill・許可を壊さないこと

## Options considered

- 今の3つの入れ方のまま、早見表だけ足す: 探す問題は解けるが、更新のたびの入れ直しが残る。
- 公開の marketplace(GitHub)から入れる: リポジトリは非公開で、Clair の版と plugin の版がずれうる。
- Clair が自分の中に directory marketplace を書き、そこから入れる(採用): Claude Code は directory の plugin をその場から読むので、
  Clair が書き直せば次の session から新しい版になる。2026-12-06 に Claude Code 2.1.337 で、入れる・その場から読む・`--plugin-dir` で
  MCP の説明文と skill が届くことを確かめた。

## Decision

- **早見表。** ハーネスに「Clair の操作」の節を足す。様子を見る・上司に見せる・任せる・カード・上司に聞く・知らせるの、よく使う command と
  引数を1行ずつ書き、MCP と CLI のどちらでも同じ名前で使えると書く。MCP server は `initialize` の `instructions` にこの節を返す(2048 文字未満)。
  チャット用のハーネスもこの節から始める。
- **plugin。** `clair@clair` に MCP server(`clair mcp serve`)、同梱の skill すべて、hooks(状態の報告・ハーネス・端末の質問を判断シートへ)を
  入れ、`~/Library/Application Support/Clair/claude-plugin` に書く。設定の「連携」の「Claude Code に Clair の plugin を入れる」と palette が
  `claude plugin marketplace add` と `claude plugin install` で入れ、`claude plugin uninstall` で外す。Clair は起動のたびに、plugin が
  入っていれば書き直す。
- **前の入れ方を外す。** plugin を入れるとき、`~/.claude/settings.json` の Clair の hooks、`~/.claude/skills` の Clair の skill(出荷どおりなら
  消し、違えば `SKILL.md.bak` にする)、user scope の `clair` MCP server(`clair mcp serve` のときだけ)を外す。Claude Code の確認を省く許可は
  `mcp__clair` から plugin の server の `mcp__plugin_clair_clair` に替える。
- 「Agent skill をインストール」は Codex など他の agent 向けに `~/.agents/skills` だけに置く。Codex の MCP は今までどおり `codex mcp add`。

## Consequences

- plugin を入れた Claude Code では、Clair の MCP ツールの名前が `mcp__plugin_clair_clair__<tool>` になり、skill は `clair:clair-card` のように
  plugin の名前が前に付く。skill の本文はツールを `file_open` のように短い名前で書く。
- plugin を入れるまで、利用者の Claude Code は前の入れ方のまま動く(早見表は MCP の説明文で届く)。
- `claude` が見つからない・失敗したときは、設定の行にその出力を出し、前の入れ方は外さない。
- 早見表は手で選んだ。よく使う command が変われば、ハーネスの節を直す。
