---
id: ADR-0034
title: "シェルの再描画範囲: state をフィールド単位で観測し、領域ごとに描き直す"
status: accepted
date: 2026-11-28
deciders: [Diwamoto]
related_projects: []
related_issues: []
supersedes: []
superseded_by: []
---

# ADR-0034: Shell render scope

## Context

オーナーは、ウインドウ・ターミナル・Project を多く開いて使うと切り替えなどが重いと感じていた(2026-11-28)。
実測すると、重い処理(走査・git・プロセス検出)はすでにメインスレッドの外で動いていた。メインスレッドを
使っていたのは SwiftUI の再描画で、`ClairWorkbenchStore.state`(1 つの `WorkbenchState`)の書き込みは
どれも約 5,000 行のシェル全体と全メニューを描き直していた(debug ビルド、5,000 ファイル + 分割エディタで
1 回 8–17 ms)。エージェントは端末のタイトル(Claude Code のスピナー)・状態報告・ファイル書き込みで
これを毎秒何度も起こす。

## Decision drivers

- 高頻度の更新源(打鍵・キャレット・端末タイトル・エージェント報告・ディスクの再走査)で、無関係な画面を
  描き直さない。
- registry・IPC・永続化が使う `WorkbenchState` は 1 つの値のまま変えない。
- 取りこぼし(更新されない画面)を構造で起こしにくくする。

## Options considered

### Option A: 重い処理をバックエンドのサーバプロセスへ移す

- Disadvantages: 重いのは処理ではなく再描画で、結果が返れば同じ描き直しが起きる。プロセス間の直列化が増え、
  エディタの hot path では `INV-PERF-006` に反する。

### Option B: `WorkbenchState` を観測可能なクラス群に分割する

- Disadvantages: registry・IPC・永続化・テストが値としての state に依存しており、変更が全域に及ぶ。

### Option C: state の観測をフィールド単位にし、シェルを独立に描き直す領域に分ける

- Advantages: `WorkbenchState` はそのまま。読んだフィールドが変わったときだけ描き直す。
- Evidence: 改修前後の同じ計測で、端末タイトル 8.0 → 1.7 ms、状態報告 7.7 → 0.08 ms、再走査 17.1 → 4.9 ms。

## Decision

Option C。

- `state` の書き込みは、変わったフィールドごとの観測スロットと、`state` 全体のスロットを通知する。ビューは
  `st.<field>`(`ClairStateReader`)で読み、そのフィールドだけに依存する。一覧に無いフィールドや `state`
  全体を読むと全体に依存する(粗くなるだけで、古くはならない)。派生プロパティは計算元のフィールドを登録する。
- シェルの view state は `@State` ではなく観測可能な `ClairAppShell.UI` に置く(`@State` は持ち主の再描画で
  しか伝わらない)。タイトルバー・サイドバー・ペイン・ステータスバー・設定・オーバーレイは `ShellRegion`
  (Equatable)で、親の再描画では描き直さない。観測できない入力(environment・`@AppStorage`・`@FocusState`・
  言語・素材)は `RegionKey` に入れる。
- 高頻度の更新源は観測される書き込みを減らす: エディタの文脈は観測せずに書き、`dirty` は最初の編集だけ書く。
  端末タイトルは 0.5 s ごとにまとめ、ディスクの再走査は 1 s 空ける。メニューバーはショートカットと言語だけを読む。

## Consequences

- 新しいビューは `st.<field>` で読む。`store.state` や `st.all` は全体依存なので、メソッド呼び出しなど必要な
  ときだけ使う。
- 領域の中で観測できない値を新しく読むときは `RegionKey` に足す。足さないとその値の変化で描き直されない。
- 端末タイトルは最大 0.5 s 遅れて出る。上限を超えて一覧から外した gitignore のフォルダの中の変化では
  再走査しない。
