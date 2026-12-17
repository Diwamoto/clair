---
id: ADR-0038
title: "カードの agent は部下として自律的に進め、短い完了報告と PR まで上げる"
status: accepted
date: 2026-12-05
deciders: [Diwamoto]
related_projects: []
related_issues: []
supersedes: []
superseded_by: []
---

# ADR-0038: カードの agent は部下として自律的に進め、短い完了報告と PR まで上げる

## Context

[ADR-0032](0032-one-agent-per-card.md) でカード1枚を agent 1体に任せたが、agent の返答が依頼に対して長すぎ、オーナーは毎回
聞き返さないと結果を確かめられなかった。オーナーは 2026-12-05 に、agent との関係を上司と部下にしたいと決めた: 部下は着手前に
必要事項を確認し、進めながら判断が要るときだけ聞き、成果物は自分でレビューを起動してから、意図を満たしたと思ったら完了報告を上げ、
PR を上げられるなら上げてよい。

## Decision drivers

- オーナーが聞き返さずに結果を確かめられること
- オーナーとのやり取りを判断シートと完了報告に絞ること
- push・PR を聞かずに進めても、取り返しのつかない操作(main への push、force push)はしないこと

## Options considered

- 返答の長さだけを skill で縛る: 聞き返しの原因(何を確かめたか・何が残るかが無い)が残る。
- 完了報告の形を決め、自己レビューと PR まで部下の仕事にする(採用)。

## Decision

- カードの agent(skill `clair-card` と `todo.run` の起動プロンプト)は次の順で進める:
  1. 着手前に、読んでも決まらず外すとやり直しになる意図・完了の条件・範囲を、判断シート1枚にまとめて聞く(無ければ聞かない)。
  2. 進めながらは、範囲・方針が分かれるときと戻せない操作の前だけ判断シートで聞く。
  3. 成果物ができたら自分でレビューを起動する(コードは Claude Code の `/code-review`、ほかはレビュー用の subagent)。
     Clair のペインに別の agent は起動しない。
  4. git のコードの変更は `git worktree add` で自分の branch を切って commit し、remote があれば push して PR を上げる。
     聞かなくてよい。main への push と force push はしない。リポジトリの指示が確認を求めればそれに従い、判断シートで聞く。
  5. 意図を満たしたら `todo update result note [pr branch]` で報告し、ペインには `結果 / 確認 / 成果物 / 未了` の 4 行だけを書く。
     途中の返答も 1〜2 行。詳しい説明はカードのフォルダのファイルに置き、報告にはパスだけ書く。
- Clair のコード・画面・コマンドは変えない(`todo.update` は `pr` / `branch` を既に書ける)。

## Rationale

聞き返しの原因は長さそのものより、確かめ方と残りが書かれていないことにある。報告の形を固定すれば短くても確かめられる。
自己レビューと PR を部下の仕事にすれば、オーナーの操作は判断シートへの回答と PR を見ることだけになる。

## Consequences

### Positive

- オーナーが読むのは判断シートと 4 行の完了報告になる。

### Negative

- カードの agent が remote に branch を push し PR を作る。不要なら PR を閉じるのはオーナー。
- 既に入っている skill は、設定の skill インストールで入れ直すまで古いまま。

## Validation

- `TodoRunTests` が同梱の skill と `.agents/skills/clair-card/SKILL.md` の一致、起動プロンプトがカードと skill を含むことを確かめる。
- 実際のカードで、完了報告が 4 行になり、聞き返さずに確かめられるかを観察する。

## Revisit conditions

- 4 行で足りず、聞き返しが続くとき。agent の PR が多すぎて邪魔になるとき。

## References

- [ADR-0032](0032-one-agent-per-card.md)、[ADR-0030](0030-decision-sheet.md)

## 追記(2026-12-06)

[ADR-0042](0042-clair-harness.md) で、進め方をすべての agent に渡すハーネスに移した。worktree は指示されたときだけ作り、完了前のレビューは規模で決め(軽微なら無し)、独立した作業は Clair の子のペインで並列に任せてよい。

## 追記(2026-12-17、オーナー決定)

PR は上げない。コードの変更は今のブランチ(main でよい)に commit し、branch・PR は指示されたときだけ作り、push は頼まれたときだけ
(2026-12-16 のハーネスと skill の変更を、依頼の起動文にも揃えた)。「agent の PR が多すぎて邪魔になる」の見直し条件に当たったため。
