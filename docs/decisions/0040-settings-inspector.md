---
id: ADR-0040
title: "設定を作業画面の上に浮かぶインスペクターにする"
status: accepted
date: 2026-12-05
deciders: [Diwamoto]
related_projects: []
related_issues: []
supersedes: []
superseded_by: []
---

# ADR-0040: 設定を作業画面の上に浮かぶインスペクターにする

## Context

設定は作業画面をまるごと覆う画面で、左にセクション一覧のガラス板、右に canvas カードの本文を置いていた。
見た目だけの検索欄、オンでも灰色のスイッチ、カードの中のカード、変えた結果が見えないこと(フォントだけ
固定のサンプルで代用していた)が重なり、オーナーは 2026-12-05 に「設定ウインドウがカッコよくない」として
全体を作り直すと決めた。10 案を比べ、作業画面を残したまま設定する「インスペクター型」を選び、その中の構成は
macOS のシステム設定に倣うことにした。コマンド型(探して変える)は spec §9 の palette で既に約束されている。

正の図は Design canvas の「設定 — インスペクター」の 3 枚(`SettingsInspector`・`SettingsInspectorEditor`・
`SettingsInspectorStates`)。

## Decision

- ⌘,(`settings.open`)は作業画面を隠さず、右に幅 330pt のガラスシート(オーバーレイの素材、半径 18)を浮かべる。
  上は titlebar の下、下は status bar の上。作業画面は暗くせず見せたまま入力を受けず、作業画面を押す・Esc・✕ で閉じる。
- 開くと必ずセクション一覧から始まる(`section` は空)。一覧はシステム設定と同じく角丸の箱にまとめた行で、
  各セクションに色付きの角丸アイコンを付ける。セクションに入ると見出しごとの箱に行が並び、‹ で一覧へ戻る。
  palette の「設定を開く: X」はそのセクションを直接開く。
- 色はインスペクターの中だけに許す: セクションのアイコンの塗りとスイッチのオン。どちらも GROUP COLORS の再利用で、
  新しい色相は足さない。インスペクターの外の chrome は今まで通り無彩色。
- 見た目に効く行(エディタ・ターミナル・ペインの配置)は、ポインタがある間、作業画面の対象のペインを
  group blue の 2pt の枠で囲む。値はすぐ反映されるので、本物のエディタとターミナルがプレビューになる
  (固定サンプルの `FontPreview` は廃止)。
- 検索欄は palette と同じ設定の索引(`settings.set` / `settings.choose` / `settings.open` の行)を引き、行を押すと palette と同じことをする。
- 使用状況はインスペクターに入らないので、`settings.open section=使用状況` はエディタのタブ(`usage:`)で開く。
- 4 つ以上の選択肢は 330pt の行に収まらないのでメニューにする(segmented は 3 つまで)。

## Consequences

- 設定中も terminal と editor は生きたまま見えており、変更を確かめるために設定を閉じる必要がない。
- 設定の画面としての状態は `settingsOpen` と `section`(空 = 一覧)だけで、command の形は変わらない。
- Liquid Glass の「chrome は無彩色」に、使用状況の画面に続く 2 つ目の例外ができる(canvas Tokens の MEANING に記載)。
- 長い注記は幅 330 で折り返して行が高くなる。読みにくければ注記をホバーに寄せる(今回はやっていない)。
