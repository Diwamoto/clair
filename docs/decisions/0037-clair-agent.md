---
id: ADR-0037
title: "チャットのペインを Clair Agent にし、モデルごとに裏側の実装を選ぶ"
status: accepted
date: 2026-12-05
deciders: [Diwamoto]
related_projects: []
related_issues: []
supersedes: []
superseded_by: []
---

# ADR-0037: チャットのペインを Clair Agent にし、モデルごとに裏側の実装を選ぶ

## Context

[ADR-0035](0035-claude-chat-view.md) / [ADR-0036](0036-chat-pane.md) のチャットのペインは「Claude Code のチャットビュー」として
作られ、画面にも「Claude チャット」「Claude Code をチャットで起動」と出ていた。オーナーは 2026-12-05 に、チャットのペインは
Claude 専用ではなく Clair 自身のエージェント(Clair Agent)であり、モデルは何でも選べる設計でなければならないと決めた。
Claude のモデルは Claude Code のラッパーで動かすが、他のモデルの裏側はそのモデルに合わせて変わる(何を使うかは未定)。

## Decision drivers

- 利用者が選ぶのはモデルで、裏側(どの CLI / API で動くか)ではない。
- ADR-0035 / 0036 の境界(資格情報に触れない、権限確認を自動で通さない、`agent.chat` の承認境界)を変えない。
- 裏側が Claude Code 1 つのうちは、差し替えの仕組みを先に作らない。

## Options considered

### Option A: Claude Code のチャットビューのままにする

- Advantages: 変更が要らない。
- Disadvantages: 他のモデルを足すときに名前・画面・仕様をすべて作り直すことになる。

### Option B: Clair Agent にし、モデルを 1 つのリストで選ばせ、モデルごとに裏側を選ぶ(採用)

- Advantages: 利用者から見た名前とモデルの選び方が、裏側が増えても変わらない。
- Disadvantages: 裏側ごとにできること(モード・effort・文脈の量り方)が違い、入力欄の一列が裏側によって変わりうる。

### Option C: 裏側を先に選ばせ、その中でモデルを選ばせる

- Advantages: 裏側ごとの違いを画面で説明しやすい。
- Disadvantages: 利用者が裏側を知る必要がある。オーナーはモデルだけを選ぶ形を選んだ。

## Decision

Option B。

- **名前**: チャットのペインは **Clair Agent**。画面の名前(⌘K の項目、`agent.chat` の題、入力欄の案内、まだ依頼の無いペインの
  見出し)は Clair Agent と呼び、Claude とは呼ばない。依頼のあるチャットの見出しは最初の依頼。
- **モデルの選び方**: 入力欄の一列のモデルは裏側をまたいだ 1 つのリスト。利用者はモデルだけを選び、Clair がそのモデルの裏側を選ぶ。
- **裏側**: Claude のモデルは利用者自身の `claude` を ADR-0035 / 0036 の stream-json で動かす(Claude Code のラッパー)。
  他のモデルの裏側はモデルごとに決め、足すときにこの ADR を改める。モード・effort・文脈などは裏側ができるものだけ出す。
  裏側が Claude Code だけのうちは、差し替え口(protocol)を作らない。コードの `ClaudeChat…` という名前は
  「Claude Code の裏側」を指すのでそのままにする。
- 裏側固有の説明(「安全かどうかを Claude Code が判断し…」「Claude Code が終了しました」など)は、その裏側の事実なので Claude Code と書く。

## Rationale

利用者が気にするのはどのモデルに頼むかで、どの CLI が動くかではない。名前とモデルの選び方を先に裏側から切り離せば、
裏側を足すときに画面と仕様を作り直さずに済む。中身が 1 つのうちに抽象を作ると、2 つ目の形を知らないまま形を決めることになるので作らない。

## Consequences

### Positive

- 他のモデルを足しても、名前・入口・モデルの選び方は変わらない。

### Negative

- 今は Claude のモデルしか選べないのに名前は汎用になる。
- 2 つ目の裏側を足すとき、session・transcript・入力欄の一列を裏側ごとに分ける作業が要る。

## Validation

- ⌘K・`agent.chat`・入力欄の案内・依頼の無いペインの見出しに「Claude チャット」「Claude Code をチャットで…」が出ない。
- 2 つ目の裏側を足すとき、モデルのリストに並ぶだけで利用者が裏側を選ぶ操作は増えない。

## Revisit conditions

- Claude 以外のモデルを足すとき(その裏側と、入力欄の一列で出せるものを決める)。

## References

- [ADR-0035](0035-claude-chat-view.md)、[ADR-0036](0036-chat-pane.md)
