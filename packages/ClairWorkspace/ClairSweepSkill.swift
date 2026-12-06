import Foundation

/// ADR-0042: the periodic cleanup skill (worktrees, branches, cards' work folders). Keep the text identical to
/// `.agents/skills/clair-sweep/SKILL.md`.
public enum ClairSweepSkill {
  public static let name = "clair-sweep"
  public static let markdown = #"""
---
name: clair-sweep
description: git リポジトリに溜まった worktree・ブランチ・Clair のカードの作業場所を掃除する。「掃除して」「worktree を片付けて」「ブランチを整理して」と頼まれたとき、または定期実行で使う。消すのは、変更が残っておらず、マージ済みか PR を閉じたものだけ。
---

# Clair Sweep

上司(ユーザー)の手を借りずに、要らなくなった作業場所を片付ける。消してよいかは機械的に決め、迷うものは消さずに判断シートで聞く。ローカルの Python と Node は使わず、シェル・`git`・`gh` だけで行う。

## 対象を集める

対象のリポジトリは、頼まれたもの。無ければ今のディレクトリのリポジトリと、`~/.clair/todo/*.md` の `worktree:` が指すリポジトリ。

```sh
git fetch --prune --quiet                       # 消えたリモートのブランチの参照を落とす
git worktree prune                              # フォルダが消えた worktree の記録を落とす
git worktree list --porcelain
git branch --format='%(refname:short) %(upstream:track)'
grep -l '^worktree:' ~/.clair/todo/*.md 2>/dev/null
```

Clair が作った worktree は `~/Library/Application Support/Clair/worktrees/<Project>/<branch>` にある。

## 消してよいもの

worktree とブランチは、次の両方を満たすときだけ消す。

1. 変更が残っていない: `git -C <worktree> status --porcelain` が空で、`git log @{u}..` に push していない commit が無い(upstream が無いブランチは、下の 2 を `gh` で確かめられたときだけ)。
2. 終わっている: 既定のブランチにマージ済み(`git branch --merged <既定のブランチ>`)、または `gh pr list --head <branch> --state all --json state` が `MERGED` か `CLOSED`。

消し方(`--force` と `-D` は使わない。squash マージで `-d` が断るブランチは、2 を `gh` で確かめたうえで判断シートに挙げる):

```sh
git worktree remove <worktree>
git branch -d <branch>
clair todo update path=<カード> worktree="" --compact   # カードが指していたら記録を消す
```

満たさないもの(変更が残る、PR がまだ開いている、確かめられない)は消さない。長く放置されているもの(最後の commit から 30 日以上)は、残す / 消すを判断シート1枚にまとめて聞く(skill `clair-card` の「ユーザーに聞くとき」。カードが無ければ `clair todo attach title="掃除"`)。

## 報告

ペインには4行だけを書く。

```text
結果: worktree <N> 個・ブランチ <M> 本を消した
確認: <消した後の git worktree list の件数など>
成果物: なし
未了: <残したものと理由。無ければ「なし」>
```
"""# + "\n"
}
