# Clair 仕様書

Status: accepted — Clair の唯一の仕様正本
Date: 2026-09-21

この 1 ファイルが Clair の仕様の正本である。作業はオーナーの都度の依頼または
GitHub Issues で扱う(旧 queue [`clair-tasks.md`](clair-tasks.md) は 2026-09-27 に凍結)。

過去に分かれていた product vision / scope / principles、native rewrite plan、
editor invariants、review invariants はこの文書に統合し、元ファイルは削除した。
ccedit(旧 Clair v1)は 2026-09-21 に製品としても資料としても廃止した。復元は
Git の archive tag から行う。

受理済みの決定記録([`decisions/`](decisions/))はこの文書の下位にあり、
矛盾した場合はこの文書が優先する。

---

## 1. 存在理由

Clair は、Daiki が会社と自宅のどちらでも不自由なく AI を使って開発するための
personal native macOS IDE である。

VS Code の editor / navigation / Git / debugging の統合体験と、Ghostty の
terminal / pane 操作の自然さを、一つの Project workspace へ統合する。別々の
アプリを行き来すると Project、terminal、agent、worktree、diff review の
context が分断される。席を離れた後も agent を進められることにも価値がある。

Clair は agent 固有の chat UI を正本にしない。通常の shell と各 CLI の raw
terminal をそのまま使えることを保証し、その周囲に Project ownership、起動
導線、通知、diff review、command automation を加える。

## 2. 製品原則

1. **Project はフォルダ、作業場所はウインドウに 1 つ**([ADR-0046](decisions/0046-project-is-a-folder.md)、
   2026-12-25 オーナー決定)。editor / terminal / diff のペインとタブはウインドウに 1 組だけで、
   それぞれが自分のフォルダを持つ。Project は担当の Mate・色・agent を動かす場所を決めるだけで、
   Git repository でなくてよい。どの Project を選んでも右のペインは替わらず、session は明示的に
   終了されるまで続く。`~/Projects` の直下のフォルダは全部、最初から選べて Mate にも頼める。
   ただし AI が触れるのは、人が一度選んだか頼んだフォルダ(`project.list` に出るもの)だけ。
2. **Editor と terminal を同格に扱う**。Clair は agent dashboard ではない。各
   pane は editor / terminal / diff を混在できる tab group であり、任意に split、
   移動、最大化、均等化できる。file tree / search / Git は sidebar を標準とし、
   必要なら pane へ開ける。
3. **Raw terminal を互換性の正本にする**。通常 shell、Claude Code、Codex、
   OpenCode が raw PTY として完全に使えることを優先する。agent 内容を TUI の
   screen scraping で推測しない。process lifecycle、bell、終了 code、公式 hooks
   等、根拠のある情報だけを補助表示と通知に使う。例外として、Clair 自身のエージェント
   (Clair Agent。モデルは何でも選べ、裏側はモデルごとに変わる。[ADR-0037](decisions/0037-clair-agent.md))
   のチャットのペインを持つ。Claude のモデルでは利用者自身の改変されていない `claude` を公式の stream-json で動かし、
   同じ会話の第二の画面にする。正本は terminal のままで、
   チャットは `--resume` で同じ会話を行き来する
   ([ADR-0035](decisions/0035-claude-chat-view.md)、置き場所は [ADR-0036](decisions/0036-chat-pane.md))。
4. **独自 editor が Clair の価値を作る**。外部 editor を前提にしない。agent に
   よる file 変更の live 反映、branch diff、merge、Project/pane integration を
   Clair 自身が所有する。VS Code extension 互換は目指さず、言語機能は LSP、
   debugger は DAP、container は Dev Container specification を利用する。
5. **Worktree は任意の execution context**。worktree は Project や agent の必須
   所有単位ではない。agent 起動時に Project root か managed worktree を選ぶ。
   managed worktree は Clair の local 管理領域に置く。
6. **Branch 全体を成果物として review する**。base branch に対する branch 全体の
   diff として review し、commit 済みと未 commit/untracked を分けて表示する。
   統合前に clean な commit 状態を要求する。採用は merge commit で行い、conflict
   は merge editor または agent への再依頼で解決する。
7. **すべての操作を command にする**。stable ID、typed parameter/result schema、
   error、risk metadata を持つ Command Registry へ登録する。palette、menu、
   shortcut、CLI、MCP は同じ command を呼ぶ。AI には `aiAvailable` な command
   だけを公開する。危険性を AI に推測させず、固定 risk と対象状態を使う
   deterministic preflight で判断する。
8. **User control と回復可能性を保つ**。agent が disk 上の file を変更した場合は
   その内容を正本とし、同じ file の未保存 buffer は破棄して live reload する。
   terminal transcript は
   session 終了後に保存しない。Claude Code、Codex、OpenCode が自身の local storage
   に保存したチャット履歴は Clair が読み取り専用で表示できる。Clair はその本文を
   複製・永続化しない。Clair の状態は Mac 内の専用 storage に保存し、
   repository を自動的に汚さない。
9. **Personal、native、macOS-only を選ぶ**。single user、自所有 device、macOS に
   最適化する。Windows/Linux、team collaboration、account system、hosted agent、
   marketplace、VS Code extension 互換のために中核を複雑化しない。
10. **体感と dogfooding を判断材料にする**。合格線は、同じ作業を ccedit より
    明確に快適に行えることとする。優先順位は一般市場の網羅性ではなく、Clair を
    使った日常開発で繰り返し発生する摩擦から決める。

## 3. 用語

- **Project**: Clair が開く local folder(root)。Git repository でなくてよい。root の外の folder を追加でき、explorer には root の横に並ぶ([ADR-0017](decisions/0017-project-extra-folders.md))。
- **Workspace**: pane/tab/sidebar の layout と表示 state。ウインドウに 1 つ([ADR-0046](decisions/0046-project-is-a-folder.md))。Project ごとに持つのは、ツリーで開いていたフォルダだけ。
- **Pane**: editor / terminal / diff を混在できる tab group。任意に split できる。
- **Agent terminal**: launch profile から起動した raw-terminal session。起動できる
  agent は `AgentProfile` registry（`packages/ClairWorkspace/WorkbenchAgents.swift`）
  が一元管理し、Claude Code / Codex / OpenCode を既定に、設定からの切り替え・
  registry への追加で他の CLI agent にも対応する。
- **Managed worktree**: Git Project に対して Clair が local 管理領域へ作る任意の
  isolated checkout。
- **Command**: UI、CLI、MCP から共通利用する typed operation。
- **Session**: daemon が所有する長寿命の PTY/process。Mac と mobile はその surface。

## 4. アーキテクチャ

```text
ClairApp                 SwiftUI app shell (macOS)
├── ClairEditorCore      text, coordinates, selections, transactions, undo, search
├── ClairEditorView      AppKit/UIKit viewport, CoreText renderer, IME
├── ClairEditorLanguage  Tree-sitter incremental parse, LSP coordinates/lifecycle
├── ClairReview          review anchors, threads, suggestions, revisions
├── ClairTerminal        libghostty surface, PTY/session bridge
├── ClairAgent           agent session, provider adapter, patch application
├── ClairWorkspace       projects, tabs, splits, worktrees, Git, commands
├── ClairDaemon          long-lived Mac session owner and mobile transport
├── ClairPushRelay       minimal APNs provider boundary
└── ClairMobile          SwiftUI client for iOS/iPadOS
```

SwiftUI は shell、navigation、inspector、review UI、mobile UI に使う。大量の
テキスト描画と入力の hot path は AppKit/UIKit の `NSView`/`UIView` と専用コアで
実装する。

製品ランタイムに次の経路を残さない。

- CodeMirror / `WKWebView` を使った editor
- CodeEditSourceEditor を中核にした editor
- `libvterm` を使った terminal 描画
- Rust bridge を前提にした編集・表示経路
- 旧 UI への機能フォールバック

**命名**: module / target / 型 / ファイル名に `v2` を含めない。`v2` は ccedit
からの移行期を指す一時的な語であり、製品にその区別は存在しない。

## 5. Editor

### 5.1 Text model

`ClairEditorCore` は UI フレームワークから独立させる。

- rope による部分更新
- UTF-8 / UTF-16 / extended grapheme cluster 間の座標変換
- 行インデックスと行 ID
- immutable revision と transaction ID
- 複数選択範囲・矩形選択・マルチカーソル
- 一つの transaction としての編集、Undo/Redo、外部変更の取り込み
- 検索、置換、正規表現、選択範囲への適用
- Tree-sitter の増分構文解析との同期
- LSP の UTF-16 range との変換

ドキュメント全体の `String` を入力や描画のたびに UI へ渡さない。保存、解析、
AI 連携などの境界で必要な場合だけ snapshot を生成する。

### 5.2 座標モデル (`INV-COORD-*`)

- `001` 正本は UTF-8 byte offset。UTF-16 code unit、Unicode scalar、grapheme
  cluster、行/列はすべてその派生であり、第二の正本にしない。
- `002` public API の offset はすべて座標空間で型付けする。裸の `Int` を offset
  引数にしない。
- `003` public offset は UTF-8 継続バイト、UTF-16 surrogate pair、grapheme
  cluster を分割しない。cursor 位置は cluster 境界へ外側 snap する。
- `004` caret 移動、選択拡張、後方削除は extended grapheme cluster 単位で動く。
  1 回の Delete で `👨‍👩‍👧‍👦`、`e`+結合アクセント、`\r\n` がそれぞれ 1 つ消える。
- `005` `\r\n` は 1 改行かつ 1 cluster。単独 `\r`、単独 `\n`、U+0085、U+2028、
  U+2029 も各 1 改行。`\r` と `\n` の間に座標を置かない。
- `006` LSP の UTF-16 位置は LSP 境界でのみ変換し、buffer 内部の index に
  UTF-16 offset を入れない。
- `007` core は文書内容に NFC/NFD を適用しない。正規化は明示的で undo 可能な
  ユーザー編集としてのみ提供する。
- `008` 不正な UTF-8 を暗黙に置換しない。未編集領域を無損失で round-trip する
  か、binary として拒否する。U+FFFD の暗黙代入は禁止。

### 5.3 Revision と不変性 (`INV-REV-*`)

- `001` revision は immutable かつ全順序。内容変更で厳密単調増加し、文書の
  生存期間内で再利用しない。
- `002` 属性のみの変更は content revision を進めない。syntax highlight、
  diagnostic、review decoration は内容編集ではない。
- `003` revision R の snapshot は immutable で、文書全体を複製せずどのスレッド
  からでも読める。
- `004` stale な結果は明示的に拒否するか rebase する。テキスト再検索で再適用
  しない。
- `005` 文書全体の `String` を typing hot path で materialize しない。snapshot は
  保存、parse、外部同期、AI 受け渡しの境界でのみ作る。

### 5.4 Transaction (`INV-TXN-*`)

- `001` すべての内容変更は atomic に適用される transaction を通る。新しい
  revision を 1 つ作るか、文書を変更しないかのどちらか。
- `002` 1 transaction 内の編集は transaction 前の座標空間で表現し、重ならず、
  同時に適用されたものとして扱う。これが multi-cursor 破損の構造的な対策。
- `003` 各 transaction は旧 revision から新 revision への position mapping を
  公開し、各位置を preserved / shifted / deleted に分類する。anchor、selection、
  fold、review thread はすべてこの mapping を通る。
- `004` 周囲の範囲が削除された位置は明示的に orphaned になる。隣の行へ暗黙に
  再配置しない。

### 5.5 Multi-cursor (`INV-MC-*`)

- `001` `SelectionSet` は常に非空、start offset 順、重複なし。重なる範囲は先に
  マージする。
- `002` N cursor 操作の正しさは「同じ単一 cursor 操作を transaction 前の文書の
  N 箇所へ独立に適用した結果と一致すること」で定義する。
- `003` 各 cursor は操作をまたいで identity と goal column を保つ。短い行を
  縦移動しても cursor が恒久的に合流しない。
- `004` 矩形選択は視覚列で定義し、全角グリフや cluster の内側に落ちた列は
  cluster 境界へ外側 snap する。

### 5.6 Undo (`INV-UNDO-*`)

- `001` 1 ユーザー操作 = 1 undo 単位。N cursor に適用した 1 打鍵は 1 回の Undo で
  戻る。
- `002` Undo はテキストだけでなく選択状態も復元する。
- `003` IME 変換中は undo 対象にしない。確定結果だけが 1 単位で undo stack に
  入る。
- `004` AI 提案の適用/取り消しは 1 単位。部分適用した場合、残りの hunk は新しい
  revision に対して再計算する(テキスト検索での rebase は `INV-REV-004` で禁止)。

### 5.7 外部 / agent 編集 (`INV-EXT-*`)

- `001` UI 外からの編集(file watcher、agent、LSP rename)も、base revision を
  明示した通常の transaction として扱う。特権的な側路を作らない。
- `002` stale な base に基づく外部編集は published mapping で rebase するか拒否
  する。生 offset で適用しない。
- `003` 未保存 buffer を disk 内容で暗黙に置換しない。乖離は明示的な conflict
  として提示する(原則 8 の live reload は未保存 marker の破棄であり、内容の
  暗黙上書きではない)。

### 5.8 性能 (`INV-PERF-*`)

- `001` 1 編集あたりの作業量は編集サイズと可視 viewport に比例し、文書サイズや
  行長に比例しない。これは調整目標ではなくデータ構造の要件。
- `002` 全行の eager layout や 1 行 1 View を行う経路を作らない。
- `003` 極端に長い 1 行も、多数の短い行と同じ viewport 制限経路で扱う。
- `004` 開いている文書の常駐メモリは byte サイズの小さな定数倍 + viewport 状態に
  収まる。
- `005` syntax highlight、diagnostic、search は cancellable な background 処理で、
  入力を止めない。欠けても見た目が劣化するだけで、正しさは損なわれない。
- `006` editor の hot path は WebView、JavaScript、プロセス間 serialize 境界を
  越えない。
- `007` シェルの state の書き込みは、変わったフィールドを読んだ画面の領域だけを描き直す
  ([ADR-0034](decisions/0034-shell-render-scope.md))。打鍵・キャレット移動・端末タイトル・エージェントの
  状態報告でシェル全体やメニューバーを描き直さない。端末タイトルは 0.5 s ごとにまとめて反映し、ディスクの
  再走査は前の走査から 1 s 空ける(Project の切り替えは待たない)。

### 5.9 回帰の下限

計測済みの失敗値は
[`EditorBaselineEvidence.swift`](../packages/ClairEditorFixtures/EditorBaselineEvidence.swift)
が機械可読な正本であり、性能テストは任意の数値ではなく
`regressionCeiling(fixture:metric:)` に対して assert する。代表値(Apple M4、
32 GiB、macOS 26.6.2、Swift 6.3.3 Release、~1164x710 viewport、13 pt
monospaced、wrap off、20 回反復の nearest-rank p95):

| 計測元 | 指標 | 値 |
|---|---|---|
| CodeEdit PoC / 10mb.swift | 初回ハイライト表示 | 4543.25 ms |
| CodeEdit PoC / 10mb.swift | 累積最大 RSS | 1077.7 MiB |
| CodeEdit PoC / long-line.ts | 打鍵 median / p95 | 684.86 / 693.29 ms |
| CodeEdit PoC / 10mb.swift | eager 初期 layout | >90,000 ms |
| CodeEdit PoC / multi-cursor | 1 操作に必要な Undo 回数 | 3 |
| CodeMirror+WKWebView / 10mb.swift | `setDocument` 往復 | 2997.26 ms |
| CodeMirror+WKWebView / 10mb.swift | 選択 20 回の bridge 転送量 | 209,714,700 bytes |

これらは近づく目標ではなく、決定的に上回るべき下限である。

fixture は
[`EditorFixtureGenerator.swift`](../packages/ClairEditorFixtures/EditorFixtureGenerator.swift)
が `10mb`(10 MiB)、`long-line`、`1mb-japanese`、`unicode-corpus` を決定的に
生成する(`scripts/editor-fixtures.sh generate`)。**UI 経路の file サイズ上限は
canonical fixture を開けるように設定する**。

### 5.10 Rendering と入力

`ClairEditorView` は行ごとの SwiftUI View を作らず、可視 viewport の行だけを
CoreText で描画する。

- 可視行の glyph/run をキャッシュする
- 変更された行とその周辺だけを再レイアウトする
- 高速スクロール時は表示用キャッシュを優先する
- caret、selection、composition、diagnostic、review marker を同じ座標系で描画する
- macOS は `NSTextInputClient`、iOS は `UITextInput` を実装し、日本語 IME、
  marked text、確定、delete を正しく扱う
- copy/paste、drag/drop、undo、accessibility、system text cursor の契約を守る
- 行番号の列をクリックするとその行を改行ごと(折りたたみ中なら隠れた行まで)
  選択し、ドラッグで行単位に広げる。⌘ クリックは既存の選択に足す
  (2026-10-16 オーナー依頼)

macOS の `NSTextInputClient` は行ローカルの UTF-16 空間で答える(文書全体の
変換を IME 往復ごとに行わないため)。iOS の `UITextPosition` は文書全体の
"composed" UTF-8 offset を持つ(UIKit が自分の保持する position object しか
問い合わせないため、文書全体コストを再導入しない)。marked text は view ローカル
の overlay で、確定時にのみ 1 transaction として buffer へ入る。

### 5.11 Editor 品質 gate

次を満たすまで editor を完成扱いにしない。

- 日本語 IME の実機操作
- 絵文字、結合文字、CRLF、巨大な単一行
- マルチカーソルの入力、削除、貼り付け、Undo/Redo
- 複数選択を含む検索・置換
- 外部変更、file watcher、agent による同時編集
- 10 MiB 級ファイルの初期表示、スクロール、編集
- syntax highlight が実ファイルで色として出ること
- code folding と soft wrap
- LSP による diagnostic、補完、定義ジャンプ、symbol 検索
- layout / input / transaction の計測と回帰テスト

品質 gate とは別に、日常作業に必要な editor 機能として次を持つ(2026-09-25 オーナー決定)。

- Markdown の live preview(編集に追従)。Markdown file は editor の中で既定でプレビューとして描き、角のボタン・⌘⇧V でその場でコード表示と切り替える。プレビューの pane を別に開いて並べることはしない(Mate の資料ビューも同じボタンで切り替える。2026-12-17 オーナー依頼)。CSV / TSV の表と HTML の preview の pane は開いたファイルに束縛され、editor が別ファイルに切り替わっても表示を保つ。別ファイルで開くと別 pane になり、同じファイルなら既存 pane に focus する。preview pane は terminal / グラフと同じくタイトルバーのタブとして並び(「プレビュー: <ファイル名>」)、元ファイルのタブを閉じても残る
- Markdown preview は app と同じく dark で描き、テーマの選択は持たない(2026-12-06 オーナー決定)。本文の文字サイズ(見出し・コードも同じ比率)は設定 › エディタで選べる
- Markdown preview の ```` ```mermaid ```` fence は WebView / JS を使わず native に描画する(flowchart と sequenceDiagram。未対応の図はコードブロックのまま表示)
- CSV / TSV の表エディタ(preview と同じボタン・⌘⇧V で開き、セル編集は buffer への 1 undo 単位の書き戻し。保存は通常の ⌘S)
- HTML / HTM のプレビュー(preview と同じボタン・⌘⇧V で開き、未保存 buffer の内容と JavaScript の動作を表示)。相対パスの local file 参照(`<link>` / `<script>` / `fetch` / ES module)はプレビュー対象ファイルと同じフォルダ内のみ解決できる(Project の外のファイルも自身のフォルダ。`..` や symlink でそのフォルダの外へは出られない)。Clair が専用 scheme でそのフォルダのファイルだけを返す。プレビュー内でのページ遷移は許可しない。JavaScript とリモートリソースはネットワーク通信できる。WebView は非永続のデータストアを使う。明示的にクリックした http/https/mailto リンクは既定のアプリで開く。フォーカス中の HTML プレビュー(WebView 内のクリックでもフォーカスする)でウインドウの再起動のキー(既定 ⌘R)を押すと、ウインドウを再起動せずそのプレビューだけを再読み込みする(`preview.reload`。palette・CLI からも呼べ、AI 不可。editor で開いていないファイルはディスクから、同じフォルダのファイルも読み直す。2026-11-30 オーナー依頼)。プレビューの大きさが変わると(ペインの幅・高さの変更、ウインドウのリサイズ)、ページの表示領域の大きさ `幅 × 高さ`(CSS px)を中央に小さく出し、変化が止まって少しすると消す。右クリックメニュー(WebKit の既定の項目に追加)の「スマホ表示」で、ページを 390 × 844 の表示領域で中央に描く(もう一度選ぶと戻る。保存しない。2026-12-14 オーナー依頼)。WebView は editor の入力・描画経路に使用しない
- 画像の表示(UTF-8 テキストでなく NSImage が読めるファイルは editor tab で読み取り専用に表示し、pane より大きければ全体が入るまで縮小して開く。クリックするとその点を中心に拡大し(原寸か全体表示の 2 倍の大きいほう)、もう一度クリックすると全体に戻る。拡大中はドラッグで動かす。右下のスライダーで全体表示〜800% を選び、ピンチと 2 本指のスクロールも使える。Mate のプレビューの画像も同じ。canvas `ImageZoom`、2026-12-24 オーナー依頼。SVG はテキストとして開く)
- 定義ジャンプの直接操作(⌘+click、F12、前後の位置へ戻る/進む)
- 言語機能(2026-10-03 オーナー依頼「LSP をめっちゃ強化」)。すべて generic LSP 経由で、server のない言語では出さない
  - 言語ごとの既定 server: gopls / typescript-language-server / pyright / rust-analyzer / sourcekit-lsp / clangd / ruby-lsp / jdtls / intelephense / terraform-ls / bash-language-server / vscode-{json,html,css}-language-server / yaml-language-server / taplo / marksman / kotlin-language-server / metals / csharp-ls / dart language-server / lua-language-server / elixir-ls / zls / haskell-language-server / perlnavigator / R languageserver / nil / lemminx / vue-language-server / svelteserver / graphql-lsp / buf lsp / docker-langserver / neocmakelsp。データ・設定形式(CSV、INI、.gitignore など)と zsh / fish / PowerShell には既定 server を持たない。PATH(ログインシェルの PATH と `~/go/bin` `~/.cargo/bin` Homebrew)にないものは動かず、状態表示だけ出す
  - status bar の server 名は menu(2026-12-01 オーナー依頼)。先頭に状態(動作中 / 見つかりません / 停止)、見つからず install 手順が分かっている server には「インストール」(新しい terminal pane を Project root で開き、手順の command を入力して実行する。手順は項目の help に出る。実行は見えるところで行う。sourcekit-lsp は「Xcode に含まれます」の表示だけ)、「サーバーを再起動」(実行ファイルを探し直して起動し直す。入れた直後に Clair を再起動しなくてよい)、「別のサーバーを指定…」(実行ファイルと引数。言語ごとに設定へ保存し、すぐ反映する)、上書きがあるときだけ「既定に戻す」
  - 設定 › エディタの「言語サーバー」に上書きの一覧(言語 → command 行)と追加・削除。上書きは Clair が実行する任意の command なので GUI 専用:`settings.languageServer` と `terminal.new`(インストール用)は AI 不可で MCP に出さない
  - hover: 修飾キーなしで単語の上に 450 ms 止めると補完と同じ見た目の popup に表示。`editor.hover` でキャレット位置
  - 引数のヒント: server の trigger 文字(`(` `,` 等)で開き、呼び出しの中にいる間は編集・移動に追従、Esc で閉じる
  - 補完: snippet は展開して最初の stop を選択(Tab での stop 移動はしない)。auto-import 等の追加編集は同じ 1 undo 単位で適用
  - rename(F2 / `editor.rename`): prepareRename の範囲に入力欄を出し、確定で workspace 全体の編集を適用する
  - クイックフィックス(⌘. / `editor.codeAction`): 選択範囲かキャレットの code action を一覧し、選ぶと編集と server command を実行する
  - server からの編集(rename、code action、`workspace/applyEdit`)は、エディタで開いている buffer へは未保存の 1 transaction として、それ以外のファイルへは disk へ直接書く。file の作成・改名・削除を含む編集は適用しない
  - ファイルの言語は拡張子(と設定の «拡張子の言語»)から自動で決め、status bar の言語ボタンで開く言語パレット(`palette.languages` → `editor.language`。コマンドパレットと同じ見た目で、分類せず全言語を名前順に 1 列に並べて検索でき、先頭に「自動検出」(指定中のみ)、今の言語に「現在」、各言語にファイルアイコンと同じアイコン。2026-12-05 オーナー依頼)でファイルごとに指定し直せる。言語は vendored tree-sitter grammar のある 60 種(2026-11-30 オーナー依頼「マイナーなやつも含めてめっちゃ」): 主要言語に加え C++ / C# / Kotlin / Dart / Lua / Elixir / Zig / Haskell / Scala / Perl / R / Nix、シェルは bash / zsh / sh / fish / PowerShell を別の言語として扱い(zsh・fish・PowerShell は専用 grammar、sh と .env は bash の grammar)、Vue / Svelte / XML / GraphQL / Protobuf、設定・ビルド系(JSONC / JSON5 / INI / properties / .env / Dockerfile / Makefile / CMake / justfile / nginx / ssh config / .gitignore / .gitattributes / git config / requirements.txt / go.mod / go.sum / diff)。判定はファイル名(`Makefile`、`.zshrc`、`.env.*`、`CMakeLists.txt` など)、拡張子の順。旧名 `shell` で保存された指定は `bash` として読む。CSV / TSV は列ごとに色を循環させて塗る(rainbow、language server なし)。指定はファイルの絶対パスごとに保存され、ハイライト・language server・整形のすべてがそれに従う
  - 整形(`editor.format`)はその言語で行う: JSON・SQL は内蔵 formatter、それ以外は server の formatting。保存時に整形は server の結果を受け取ってから再保存する
  - ファイル内のシンボル(⌘⇧O)と問題の一覧(⌘⇧M、開いている文書の診断を重要度順)を参照一覧と同じ palette に出す
  - 保存時に `didSave` を送る

見た目の基本として次を持つ(2026-09-26 オーナー決定)。

- 見た目の正(2026-12-05 作り直し): SwiftUI のトークンから生成した部品集 Clair Design System と、その部品だけで画面を組んだ Design canvas「Clair UI」(手順は `clair-workbench-sync`)。この spec が名前で指す板(Tokens、設定 — インスペクター、チャット(刷新) など)はアーカイブした旧 canvas のもので、その値は Design System の README と部品が引き継いでいる

- カラースキーム: app chrome、editor の syntax 色、terminal の色は 1 つの scheme で描く。Liquid Glass の壁紙が黒いので Mac は常に dark で描き、外観の設定は持たない(2026-12-01 オーナー決定)。scheme は Clair 同梱の定義だけで、VS Code テーマ互換や外部テーマの読み込みは約束しない
- 素材: chrome は Liquid Glass だけで描く(2026-12-01 オーナー決定でクラシックと素材の設定を廃止)。無彩色の黒い壁紙の上に、sidebar を半透明のガラス板(白 8%・blur・上縁のハイライト・角丸 16・外周 8px の余白)として浮かべ、status bar は壁紙に溶かす。editor / terminal の本文は両方とも不透明な `canvas` のままで、その面を角丸のカードにする(読む面は透かさない)。分割したペインはそれぞれ独立したカードにし、間(8px)に壁紙を見せる。フォーカス中のカードは縁を明るくする。設定は作業画面を覆わず、sidebar の中に開く(下の「設定」)。sidebar の各パネル(explorer・変更・ファイルブラウザ・デバッグ)は見出しと選択行の塗り(`Wash.medium`)を共通にする。見出しは 13pt semibold・字間 0.6・`textQuiet` の小見出しで、件数は題の右のバッジ(status bar ホバーと同じカプセル)にし、一括操作などの付記は右端に `textQuiet` で置く。行より小さく太くして、行とも注記とも区別する(2026-12-05 オーナー決定)。折りたためる見出し(Mate の一覧の「後で見る」「ほかの agent」)だけは行の題と同じ 14pt semibold・字間なしにする(見出しの大きさでは読めなかった、2026-12-23 オーナー依頼)。文字は行の 14pt と、注記・見出しの 13pt の 2 段で([ADR-0047](decisions/0047-one-token-scale.md))、パネルの題・行・入力欄(コミットメッセージ、チャット検索、デバッグの構成と PID)は同じ部品と同じ 8pt の inset で描く。各パネルの先頭は status bar ホバーの見出しの帯と同じパネルヘッド(角丸のタイルに入れたアイコン・title サイズの題・件数バッジ・右端のチップか操作 1 つ、下に薄い罫線)にする: explorer は Project 名(クリックでツリーを畳む。見出しの大きさでは名前として小さすぎた、2026-12-08 オーナー決定)、変更はブランチのチップ、エージェントは「＋ チャット」、HTML ツールは一覧を開くボタン。パネルの常設の操作(コミットグラフを開く・HTML のドロップ先)は下の帯(wash-faint と薄い罫線)に置く。空のセクションとパネルは muted の 1 文で済ませず、status bar ホバーの 1 行の状態と同じ状態カード(タイル・何が無いか・どうすれば増えるか)を 1 つだけ置き、muted の注記は読み込み中などの一時的な状態だけに使う(2026-12-11 オーナー依頼): デバッグは待機中にこれと「ブレークポイント」だけを出し、変数とコールスタックは停止中だけ、デバッグコンソールは出力があるときだけ出す。余白・角丸・高さ・文字・色・線・影はどの画面も [ADR-0047](decisions/0047-one-token-scale.md) の段だけで描く(ステータスバーとパンくずの寸法は例外): 角丸は control 8 / card 12 / panel 16、文字は 16 / 14 / 13、status bar 上・タブ間の罫線は引かない。タブはペインの上の 26pt のカプセル。検索欄は黒い窪みのカプセル、sidebar は階層ごとにガイド線、status bar の項目は塗らない(押せる項目も文字だけでホバーの洗いだけ。カプセルは楕円に見えた、2026-12-15 オーナー決定)、status bar の項目は窓の縁とパネルの縁の間の帯の中央に置き、ボタンと segment はカプセル、パレット・右クリックメニュー・通知・ダイアログは半透明のガラスシートにする。status bar の項目のホバー(ブランチ・同期・言語サーバー・セッション・判断待ち・利用枠・CPU / メモリ・バージョン・Git の失敗)も OS の popover ではなく同じガラスシートを項目の 6pt 上に矢印なしで浮かべ(幅 360、右半分の項目は右揃え)、見出し(角丸のタイルに入れたアイコン・題・件数・右端のチップ)、本文、下の帯(「クリック」のキーと押したときの動作・ボタン・右端に薄い補足)の 3 段にする。何も無いときは 0 件を並べず 1 行の状態(例: 「同期済み」)にする(2026-12-10 オーナー決定)。値は Design canvas の Tokens `MATERIAL — glass` が正。OS の「透明度を下げる」がオンのときは同じ配置のまま、ガラスの blur をシステムが不透明な面に置き換える
- サイドバー([ADR-0046](decisions/0046-project-is-a-folder.md)、2026-12-25 オーナー決定): 左はサイドバー 1 枚で、activity bar は持たない。上端に信号機ボタンとたたむボタン、その下に依頼・ファイル・検索・変更・HTML ツール・「…」(ファイルブラウザ、実行とデバッグ)・設定のアイコンを横 1 行に並べ、左で選び、右に開く。検索は Project 全体の検索(⌘⇧F)を開き、サイドバーの中身は変えない。アイコンは 16、押せる面は 32、選んでいるものは角丸 8 の面で塗り、依頼を見ていない間にあなた待ちがあれば依頼のアイコンに黄色の点を付ける。言葉のないアイコンは、ポインタを 0.3 秒置くと名前とキーを出す(アプリ全体。macOS 標準のヘルプを `NSInitialToolTipDelay` で早める。2026-12-30 オーナー依頼)。幅は右端のドラッグで 288〜600 に変えられる(既定 288。アイコンの行が入る幅より狭くはしない)。サイドバーは消さず、⌘B・右上のボタン・狭くするドラッグで信号機の幅(80)までたたむ。信号機はどちらでもサイドバーの中の同じ場所にある。たたむとアイコンの行は縦 1 列になり、依頼の一覧は顔(32、開閉で同じ大きさ、横に動かない)だけを残して、見出しは罫線になる。あなた待ち(黄)・止まった(赤)・未読(白)は顔の角の点で示し、名前と時間はヘルプで読む。ほかの画面では中身を出さない。アイコンを押すとその画面で開く。動きは画面切替と同じ長さ(`Motion.screenDuration`)で、名前は前半に消える。視差効果を減らす設定ではすぐに切り替わる。依頼の一覧の先頭は「＋ 新しい依頼」の行で、その下に依頼と過去の検索欄を置く
- タブ([ADR-0046](decisions/0046-project-is-a-folder.md)、2026-12-25 オーナー決定): 専用の列は持たず、タブは自分のペインの上(34pt の行)に出す。重ねたペインと、エディタのファイル・差分が並び、2 つ以上なら 26pt のカプセルの行(幅 72〜180、入りきらなければ横スクロールと一覧のボタン)、1 つならペインの見出し、ホーム画面だけなら何も出さない。左で選んでいるリポジトリ(追加フォルダを含む)の外のファイル・ターミナルには、名前の右に「· リポジトリ名」を添え、パンくずもその名前から始める。× は選んでいるタブとポインタを置いたタブに出し、未保存のタブはポインタを置くまで × の代わりに点を出す。タブを別のタブへドラッグすると(`tab.reorder`)その位置へ動き、ペインの端へドラッグするとその側に分割する(`tab.split`)。Project のグループ・＋・列の開閉・エージェントのタブの画面の表示は無くした
- 設定([ADR-0040](decisions/0040-settings-inspector.md)、2026-12-05 オーナー決定。2026-12-25 オーナー決定でサイドバーの中へ移した): ⌘,(`settings.open`)と上の行の歯車は、サイドバーの中身を設定に替え、その間だけ幅を 400pt に広げる(たたんであれば開く)。作業画面は設定の間も普通に押せる。開いたときはキーボードが設定に移り、Esc で前の画面に戻る。ペインを押すとキーボードはそのペインに移り、Esc もペインのものになる(設定は開いたまま)。行の操作部品がラベルに 150pt を残せないとき(3 択の segmented など)は、ラベルの下に置く。開くとセクション一覧(macOS のシステム設定と同じく、色付きの角丸アイコン付きの行を角丸の箱にまとめる)から始まり、セクションに入ると見出しごとの箱に行が並び、‹ で一覧に戻る。palette の「設定を開く: X」はそのセクションを開く。色は設定の中だけ(アイコンの塗りとスイッチのオン、GROUP COLORS の再利用)。エディタ・ターミナル・ペインの配置に効く行は、ポインタがある間その対象のペインを group blue の 2pt の枠で囲み、値はすぐ反映する(作業画面がそのままプレビュー)。上部の検索は palette と同じ設定の索引を引く。使用状況はサイドバーではなくウインドウ中央のモーダルで開く(下の「使用状況」、2026-12-23 オーナー依頼)。選択肢が 4 つ以上の行はメニューにする。値は Design canvas の `Settings` / `SettingsEditor` が正
- 表示言語(2026-09-30 オーナー依頼): Mac app の UI は English(既定)と日本語を持ち、設定 › 一般「言語」で再起動なしに切り替える。`clair` CLI の help と error message も同じ設定に従う(§9)。command id と agent 向け skill 本文は翻訳しない
- 括弧の色分け(2026-09-29 オーナー決定): `()` `[]` `{}` を入れ子の深さで 3 色循環させる(VS Code の bracket pair colorization と同じ色)。文字列・コメント内の括弧は対象外、対応の取れない括弧はエラー色。tree-sitter の構文木から求めるので grammar のある言語だけ
- 言語ごとのファイルアイコン: file tree、editor tab、検索結果、quick open、言語メニューで拡張子・既知ファイル名から言語アイコンを出す。未知の種類は汎用アイコン
- 拡張子の言語: 設定 › エディタ「拡張子の言語」(拡張子と言語セレクトの行リスト、＋で追加) が組み込みの拡張子判定より優先される。既定は `tpl=terraform`。未知の言語名は無視して組み込み判定へ落ちる
- 偽文字の警告(2026-10-15 オーナー依頼): エディタと差分・コードレビュー表示で、フォントでは区別できない文字に赤い下線を引く(同じ字形で描かれるのが正しい挙動なので、描画側で示す)。対象は、制御文字(タブ以外の C0・DEL・C1)、ゼロ幅文字・bidi 制御・タグ文字、NBSP などの紛らわしい空白、紛らわしい記号(ギリシャ語の `;`、`−` など)。ASCII 英字の直後や連続して現れる異体字セレクタ・結合文字も対象。ASCII 英数字と同じ単語に混ざったキリル・ギリシャ・アルメニア・チェロキー文字、数学用英字、ローマ数字、全角英数字(`аma` の `а` など)も対象にする。全角スペースは「空白文字を表示」がオンのときだけ対象にする。エディタでは下線の文字にポインタを乗せると `U+0430 CYRILLIC SMALL LETTER A` の形で文字を表示する
- フォントと表示(2026-09-29 オーナー依頼): 設定 › エディタ・ターミナルの「表示」で、それぞれフォント(インストール済みの等幅フォント、既定はシステム等幅)と文字サイズ(既定はエディタ 12・ターミナル 13。1〜100 pt の任意の値を数値で入力でき、小数も可。2026-11-30 オーナー依頼)を選べる。エディタは行番号の表示、ターミナルはカーソルの形(ブロック / バー / 下線)と点滅を切り替えられる。変更は開いている editor と実行中の terminal へ再起動なしで反映する。⌘= / ⌘+ と ⌘- はフォーカス中のペインだけの文字サイズを 1pt ずつ 1〜100 の範囲で上下し、⌘0 でそのペインを設定の大きさに戻す(2026-11-30 オーナー依頼でペインごとに変更。以前はエディタとターミナルがそろって変わった)。ペインごとの増減は設定の大きさからの差として Project のレイアウトに保存し、設定を変えると差を保ったまま動く。ターミナルは Ghostty のサーフェスごとの文字サイズで反映する。未インストールになったフォントはシステム等幅で表示する
- ターミナルのスクロールバック(2026-12-01 オーナー依頼): 設定 › ターミナルの「スクロールバック」で遡れる行数を 0〜1,000,000 の任意の整数で入力できる(既定 10,000)。Ghostty の `scrollback-limit-lines` として渡し、バイト上限(`scrollback-limit-bytes`)は外して行数だけで制限する。行の削除は Ghostty のページ単位なので実際に残る行は設定より少し多くなりうる。変更は新しく開いた terminal から反映する(Ghostty が既存の surface には適用しない)
- ミニマップ(2026-12-01 オーナー依頼で対象外から外した): editor の右端、スクロールする本文の外に幅 76pt の列を置き、各行を 1 列 1pt・1 行 2pt の棒(先頭 64 列まで、タブは 4 の倍数まで進む)でトークンの色の 55% の濃さで描く。キャレットの行は白 40%、表示中の範囲はスライダー(白 6%、ポインタを乗せる・ドラッグ中は 10%)。ファイルの行数が列に収まらないときは、列に出す範囲がスクロール位置に比例して動き、両端まで届く。クリックでスライダーの中央をポインタの位置へ動かし、そのままドラッグでスクロールする。境界の罫線は引かない。描くのは列に収まる行だけで、1 行から読むのは先頭 64 列ぶんまで(`INV-PERF-001`・`003`)。折り返した行の 2 行目以降は空けて描く。ミニマップを出している間は縦のスクロールバーを出さない(スライダーがその役を担う。横のスクロールバーは残す。2026-12-05 オーナー依頼)。設定 › エディタ «ミニマップを表示»(既定 on)で消せる。値は Design canvas の Glass — Workspace のエディタが正

AI inline 補完(2026-09-27 オーナー決定)、VS Code extension 互換、独自 plugin runtime は対象外。
inlay hint と semantic token は未対応(editor の描画に inline の仮想テキストを持たないため)。

## 6. AI review

Explorer の「このファイルをレビュー」「このフォルダをレビュー」「この Project を
レビュー」は、まずレビュー画面を開く。対象はファイルならその 1 つ、フォルダなら
配下の全ファイル、Project なら全ファイル(git ignore 済みを除く)。画面は左に
Explorer と同じ階層ツリー(対象ファイルだけ。フォルダは開閉でき、ファイルには
コメント数)、右に差分ではない単一のエディタ表示(editor と同じフォントと
シンタックスハイライト、行番号は 1 列)を置き、閉じる操作はヘッダーの 1 つだけ。
差分ビューとは別の画面で、hunk・左右比較・提案は持たない。利用者は各ファイルの
全行にコメントを付けられる(差分の有無に関係しない)。画面に出すのは利用者自身の
未解決コメントだけで、agent が `review.comment` で返した指摘は差分ビューに残る。
右下に浮かぶ「送信先」ボタンのメニューで `AgentProfile` registry の agent(既定は
Claude Code / Codex / OpenCode)を選ぶと、対象ファイルの利用者の未解決コメントを
`<root>/.clair/reviews/<日時>.json`
(`review.threads` と同じ形。フォルダの `.gitignore` で変更として出ない)に保存し、
その Project の root で agent を対話モードで起動し、「この JSON を読んで全コメントに
対応して」を最初のメッセージとして送る(batch 実行ではないので、対応後も agent は
terminal に残り会話を続けられる。`agent.launch` の `opening` = profile の `open` 形式。
最初のメッセージを渡す対話形式を持たない CLI はメニューに出さない)。送ったコメントは
resolved になる。未保存の editor buffer を含む対象
ではメニューを無効にし、ディスクと異なる内容を黙って渡さない。この操作は既存の
agent launch と同じ Project / session / 承認境界を通る。

一括送信の前に都度質問できるよう、レビュー画面を開くと既定の Agent を Project root で
対話モードで起動し、その terminal を画面の右側に出す(2026-10-26 オーナー依頼)。
レビュー画面を開くことを起動の承認とする。同じ Project で別の対象のレビューを開き
直しても同じ agent を使い続け、レビュー画面が消える(閉じる・送信・Project 切替)と
その agent の terminal を閉じる。

agent 側から指摘を返す経路として `clair review comment` / `review suggest` /
`review threads` を残す。

review コメントは行番号や画面上の吹き出しとして保存しない。anchor は最低限
次を持つ。

- file identity
- document revision
- UTF-16 range
- start/end の line ID
- 周辺テキストの hash
- コメント本文、author、thread、status

status は `attached` / `stale` / `orphaned` / `resolved`。編集で行番号がずれても
line ID と周辺 hash で再配置を試み、確信が持てない場合は勝手に移動せず stale
として表示する。

AI からの変更提案はテキスト差分ではなく editor transaction に変換する。

- Apply: transaction として適用
- Reject: 提案を破棄
- Partial apply: 選択した hunk だけ適用
- Undo: 通常の編集と同じ undo stack に入る
- Apply 後に関連 review を再評価し、解決 / stale を更新する

provider 固有のイベント形式は `ClairAgent` の内部 adapter に閉じ込め、review /
編集 / session のモデルは provider 非依存にする。最初の semantic provider は
OpenCode とする。ただし原則 3 のとおり raw terminal が正本であり、semantic
adapter は追加層である([ADR-0002](decisions/0002-layered-agent-remote-control.md))。

## 7. Terminal と session

表示と session 所有権を分離する。

- libghostty は terminal emulation、font、GPU rendering、入力表示を担当する
- PTY、process、resize、session persistence は `ClairDaemon` が所有する
- surface は session へ attach / detach できる
- **Mac と mobile は同じ session の別 surface である**。Mac GUI が自前の PTY を
  持つ構成は仕様違反とする
- raw replay は alternate screen、サイズ、scrollback を考慮する
- update 再起動中も PTY/session を維持し、新 process へ reattach する
- window を閉じても background service は継続し、明示的な Clair 終了で停止する。⌘Q は確認してから終了するが、ログアウト・再起動・システム終了(macOS アップデートを含む)では確認を出さずに終了し、次の起動で保存済み workspace と agent の resume から復元する(2026-10-22 オーナー依頼)。window を閉じて開き直しても editor の未保存 buffer と preview の対象ファイルは残る(preview の対象は workspace に保存し、再起動後も復元する)。window は閉じて開き直しても(`clair open`・Finder から開いたときも)前回の大きさと位置で開く(2026-11-27 オーナー依頼)
- コマンドパレットからウインドウのみ、またはアプリ全体を再起動できる。ウインドウの再起動(既定 ⌘R。キーはフォーカス中の HTML プレビューではそのプレビューの再読み込みになる)は editor buffer と daemon session を保持して表示を作り直す。アプリの再起動は未保存の editor 変更がある場合は実行せず、保存済み workspace と daemon session に再接続する(再接続した terminal には daemon が覚えている最後のタイトル(OSC 0/2)を 1 度だけ送り、ペインのヘッダーやタブの名前を保つ。2026-12-07 オーナー依頼)
- terminal の ⌘クリックは http/https を既定のブラウザで、既存ファイルのパス(`file://`、絶対、`~/`、pane の起動 cwd からの相対。`:行:列` 付き可)を Clair の editor で開く。それ以外の scheme や local file の実行は行わない
- agent 実行中は電源接続時に idle sleep を抑止する(battery 時は設定)
- `clair attach` は daemon の応答が control timeout を超えても pane を終了せず、同じ
  cursor から read を再試行する。daemon 側が request の読み取りで timeout した応答
  (`request_timed_out`)も同じ扱いにする。timeout した input・daemon に届かない input は
  再送せず、拒否された input と同じく bell を鳴らして破棄する(input の失敗では pane を終了しない)。
  それでも daemon を失って `clair attach` が終了した pane は、バナーのボタンか任意のキーで同じ key に再接続する
- terminal の process が終わったら、その pane は自動で閉じる(シェルの `exit`、agent の終了、委譲した子。裏のターミナルと、左で
  選んでいないリポジトリのターミナルも。2026-12-23 オーナー依頼)。終わったかどうかは画面ではなく daemon に聞き(検出 tick の 2 秒ごとと、画面が終了を伝えたとき)、
  同じ daemon の実行(`instanceID`)が動かしていたものがなくなったときだけ終わったとみなす。daemon の停止・再起動・応答なしでは閉じない。
  始まって 3 秒以内に終わった pane は、エラー(command not found など)を読めるように残す(委譲した子と裏のターミナルは残さない)。
  委譲した子は閉じたあとも、Clair が動いている間は同じ key で `agent.status` / `agent.wait` / `agent.output` に答える(終了 code を残さずに
  終わった子は `exited -1`)。それ以外の pane は ⌘⇧T で開き直せる

ペアリングは一回限りの承認、端末鍵、challenge、権限 scope、明示的な revoke を
持つ。LAN trust をそのまま採用せず、private route を前提にし、平文 WebSocket を
既定にしない。

## 8. Workspace、Git、worktree

- Git の有無を問わず local folder を Project(リポジトリ)として一覧に置く。status bar の左端のリポジトリ名を
  押すと一覧(ブランチ名を添える。Git の無いものは「Git なし」)から選べ、替わるのはファイルツリー・検索・⌘P・Git の
  表示と操作・コミットグラフだけで、右のペイン・タブ・フォーカスは動かない([ADR-0046](decisions/0046-project-is-a-folder.md))。
  一覧は最後に使った順で、その下に `~/Projects` の直下のまだ使っていないフォルダが名前順で続く(隠しフォルダと、
  リンクされた worktree は出さない)。選ぶか、⌘⇧I でその Mate に頼むと、使っているフォルダに加わる(頼んだだけでは左の選択は
  変わらない)。並んでいるだけのフォルダは AI の command の対象にならず、左の選択を替える `project.switch` は AI から呼べない。
  同じ名前のフォルダが既にあれば「名前 2」になる(依頼・通知・記憶は名前で結びつくため)。
  その隣のブランチ名から選ぶ一覧には、同じリポジトリの worktree のフォルダも並び、選ぶとそのフォルダに移る
- ペインとタブはウインドウに 1 組で、違うリポジトリのものが並んでよい。ファイルのタブは絶対 path、terminal とチャットは
  自分の key(`root#pane`)で自分のフォルダを覚える。ペインの分割はそのペインのフォルダで、⌘J などは左で選んでいる
  フォルダで始める。Clair の terminal / チャットからの command は、左の選択ではなく呼び出し元のフォルダを対象にする
- ADR-0046 より前の `workspace.json`(Project ごとの並び)は、最初に開いたときに 1 組にまとめる: 表示中だった Project の並びは
  そのまま、ほかのタブ・ターミナル・チャット・プレビューは同じ種類のペイン(無ければフォーカス中のペイン)の後ろに重ねる。
  key は変えず、動いている terminal は止めない。書き換える前に元のファイルを `workspace.before-<日時>.json` として同じ
  フォルダに残し、残せないときは書き換えない。読めない `workspace.json` は、新しく始める前に
  `workspace.unreadable-<日時>.json` として残す(こちらは残せなくても起動は続ける)
- Project にフォルダを追加すると([ADR-0017](decisions/0017-project-extra-folders.md))、explorer は root と追加フォルダを同列の section として出し、Clair が起動する Claude Code の agent には `--add-dir` で全フォルダを context として渡す(起動時点の構成で固定)
- status bar のリポジトリ名の右クリックで、色、表示名、folder の追加、通知のミュートを変え、一覧から外せる
  (`project.close`。その Project のターミナルかチャットが開いている間と、最後の 1 つは外せない。開いているファイルは
  そのまま残る)。これらは Project に保存され、再起動でも残る。追加 folder の Git status、file 監視、terminal / agent の cwd は
  root だけが対象になる
- サイドバーの Mate パネル(上の行の先頭の「依頼」。[ADR-0045](decisions/0045-one-screen.md)、Design canvas の `Main` / `OnePast`)は、
  Mate への依頼・手で起動した agent(チャットのペインと terminal)・過去のチャット(Claude Code / Codex / OpenCode)を 1 つのパネルに出す。以前のエージェント パネルはこれに置き換えた。
  - 一覧は Project で分けず、最後にあなたが話した順に並べる。依頼の行の中身は下の Mate の項のとおりで、作業中は 2 行目に最後に呼んだ
    tool を出す。押すと会話の列の中身が替わり(`mate.open`)、Project は切り替わらない。⌥↑↓ は会話にキーボードがあるときだけ効く(エディタでは行の移動)。
  - 手で起動した agent は依頼に混ぜず、依頼と「後で見る」の下の折りたたみ見出し「ほかの agent N」にまとめる(2026-12-23 オーナー決定)。並びは依頼と同じで、時刻の分からないものはその中の一番上。検索でも分けたまま絞る。開閉はこの Mac に覚え、1 つも無ければ見出しも出さない。
  - agent の行は provider のアイコン(`ProviderBrandIcon`)・題・状態(作業中 <経過> / 入力待ち / あなた待ち / 完了 / 待機中 / 正常終了 / 止まった)と、2 行目に provider・いましていること・Project を出す。
    押すとそのペインへ移り、⌘クリックか右クリックの「右に並べて開く」で右に並べる。右クリックに「ターミナルで開く」(チャットのペイン)と「閉じる」。依頼の agent は依頼の行だけに出す。
    terminal の Claude Code は、その process の `~/.claude/sessions/<pid>.json`(Claude Code が動いている CLI ごとに書く `sessionId` と `idle` / `busy`)で session を知り、
    hook の報告がなくても `idle` の間は待機にする。題は terminal が自分の題を付けていなければ会話記録の最初の依頼(2026-12-05 オーナー依頼。記録は先頭 256 KiB と末尾 1 MiB だけ読む)。
  - 依頼の末尾の折りたたみ見出し「後で見る N」に、相手の返事待ちなどですぐ進められない依頼を置く(2026-12-22 オーナー依頼)。依頼の右クリックの「後で見る」(作業中とアーカイブ済み以外)で置き、
    「一覧に戻す」で戻す(`todo.update later=true|false`)。依頼の行は、一覧・「後で見る」・「過去」の間をドラッグでも移せる(2026-12-23 オーナー依頼。「過去」に落とすとアーカイブ、「過去」から出すとアーカイブから戻す)。落ちる先を枠で示し、作業中の依頼は「後で見る」に落とせない。「後で見る」が空か見えていないときは、ドラッグの間だけ「過去」の上に「後で見る」の帯を出す。検索中はドラッグしない。置いても agent と開いている会話はそのままで、行は枠と選択肢を出さず、置いてからの経過時間を出す。置いた順の新しいものが上。開閉はこの Mac に覚える。
    置いたあとにあなたか Mate が発言した、Mate が質問・確認待ち・報告をした、また作業中になった、のどれかで自動で一覧に戻る(`Mate.aside`)。「すべてアーカイブ」・⌥⇧↑↓は、置いた依頼を飛ばす。
    一度置いた完了とアーカイブから戻した完了は、`board.doneDays` を過ぎても「過去」に移さない(アーカイブすれば移る)。置いたまま「完了にする」を押したものは待ちが終わったので、ふつうの完了として扱う。検索では一覧と一緒に出る。
  - 下端の「過去」を押すと、アーカイブした依頼と過去のチャットが列の下からせり上がる。日ごとにまとめ、「Mate ごと」「まとめない」にも替えられる。閉じている間は右端の「すべてアーカイブ」で既読の完了をしまう。件数は増え続けるだけなので出さない(2026-12-23 オーナー依頼)。
    依頼の session と一致するチャット、いま開いている agent の会話、依頼の題を付けるための `claude -p` の記録は出さない。30 日より前のチャットは「1 か月以上前のチャットも表示」を押したときだけ読む。
    チャットを押すと、エディタに読み取り専用のタブで開く(`history.open`。左の選択は変わらない)。
  - 検索欄は 1 つで、依頼(アーカイブを含む)・agent・過去のチャット(タイトル・directory・依頼文・最後の返答)を、全語を含むものへ同時に絞る。照合は main thread の外で行い、次の文字が打たれたら途中でやめる。結果が出るまでは直前の表示を残す。
  - ＋ は ⌘⇧I の頼むバーを開く。新しいチャットは ⌃⌘N と起動メニューから始める。
  - Claude Code の session が spawn した subagent(`~/.claude/projects/<slug>/<session>/subagents/agent-<id>.meta.json`)は、会話の入力欄の上の行と、一覧の行の右クリックの「サブエージェント N」に
    開始順で出す(説明・agentType・実行中 / 完了)。agent 検出の tick(2 秒)ごとに meta ファイルだけを読み直し、選ぶとその transcript を読み取り専用のチャットタブで開く(再開はできない)。
    agent が動いている間だけ出る。Codex / OpenCode は subagent の保存形式が違うため未対応。
  - あなた待ちの合計は status bar の「あなた待ち N」に出し、⌥⇥ で次のあなた待ちのペインへ移る(裏で動いている Mate なら、ターミナルではなくその依頼の会話。通知と「N セッション」の一覧を押したときも同じ)。ほかのパネルを見ている間は、Mate のアイコンに黄色の点を出す。
  チャットはコンシェルジュと同じ見た目で、依頼は右寄せの吹き出し、agent の最後の返答は
  provider の見出しの下に吹き出しなしの Markdown(コードはコピー付きのカード)で示し、それまでの途中発言と
  provider が読める形で保存した thinking(Codex の reasoning summary、OpenCode の
  reasoning、Claude Code の未 redact の thinking)は「途中経過 N 件」の折りたたみ
  行へまとめて既定で閉じる。provider は途中発言と返答を区別して保存しないため、
  位置(次の依頼の直前の最後のテキスト)で返答を決める。
  チャットは左端のエディタにファイルと並ぶタブとして開き(複数開ける)、本文は
  エディタのフォントサイズ(⌘= / ⌘-)に合わせて表示する。
  チャットを開くと「ターミナルで再開」で、その provider の resume コマンド
  (`claude --resume` / `codex resume` / `opencode --session`)を新しい terminal で
  実行する。既存の agent launch と同じ承認境界を通り、cwd は Project root のため、
  チャットの directory の Project で実行し(左の選択は変わらない)、どの Project でもないときは無効にする。再開コマンド
  (`cd <directory> && <resume コマンド>`)は常にコピーできる。チャットのタブは
  ファイルタブと同じく ⌘W で閉じ、⌘⇧T で開き直せる
- Clair Agent のチャットのペイン([ADR-0037](decisions/0037-clair-agent.md))は、モデルを裏側をまたいだ 1 つのリストで選ばせ、
  モデルごとに裏側を選ぶ。画面では Clair Agent と呼び(依頼の無いペインの見出し・⌘K・入力欄の案内)、Claude とは呼ばない。
  今の裏側は Claude のモデルだけで、Claude Code のチャットビュー([ADR-0035](decisions/0035-claude-chat-view.md))として利用者自身の `claude` を
  `claude -p --input-format stream-json --output-format stream-json --verbose --include-partial-messages
  --permission-prompt-tool stdio`(新規は `--session-id`、再開は `--resume`、動いている terminal の会話から開くときは `--resume <id> --fork-session --session-id <新しい id>` で分岐させ、1 つの会話に 2 つの process が書かないようにする)で選んだ作業場所に起動し、同じ会話を
  チャットのペインに出す([ADR-0036](decisions/0036-chat-pane.md)。図は Design canvas の「チャット(刷新)」の板)。Clair は資格情報を読まず、保存せず、中継しない(login は Claude Code 自身)。raw terminal
  が正本で、チャットは第二の画面。チャットは terminal と同じ独立したペインで(分割・⌘W・
  フォーカス移動は他のペインと同じ。閉じたチャットは Mate パネルの「過去」から開き直す)、process は 1 ペインにつき 1 つで GUI が所有する(daemon の PTY session とは違い、
  ペインを閉じるか Clair を終了すると終わる。会話は Claude の JSONL に残る。復元されたペインには process が無く、
  「チャットを再開」で `--resume` から起動する)。
  - 入口はすべて `agent.launch` と同じ承認境界の command `agent.chat [resume | fork]`(external、AI 不可)を通る: ⌃⌘N(新しいチャット)、
    起動メニュー
    (⌘K)の「Clair Agent を開く」、Claude の履歴タブの「チャットで再開」(「ターミナルで再開」の隣)、
    focus 中の Claude terminal の session id が hooks で分かっているときの「チャットで開く」。
  - 開く場所: 新しいチャットは送る前に Project(開いている Project / Project なし = ペインはそのままで `~/Projects` で動かす /
    フォルダを選ぶ = そのフォルダを Project として開いてから移す)と作業場所(Project のルート /
    新しい managed worktree / 既存の worktree)を選べる。既定は ⌃⌘N を押したときにフォーカスしていたペインの Project のルート。
    最初の依頼を送るとその場所を cwd に起動し、以後は変えられない。新しい worktree は送った時点で作り(枝の名前は最初の依頼から
    案を出し、直せる)、チャットを閉じても残す。場所はペインの右上に `Project · 枝`(Project のルート以外で動くときはそのフォルダ)で出す。
    再開は Claude Code が会話に記録した `cwd` で開き(左の選択は変わらない)、
    その場所が消えていれば Project のルートで開くか聞く。
  - 画面は IDE のエージェントパネル(Cursor / VS Code)の形の 1 本の列で、幅はペインいっぱい(左右の余白は入力欄と同じ 24、狭いペインは 12)。依頼・返答・tool・途中経過・権限確認はすべて左寄せで上から流れ、依頼は枠付きのカード(角丸 10。10 行か 1000 字を超える依頼は先頭だけ出して「続きを表示」/「折りたたむ」で開閉する。Claude Code と同じ。2026-12-08 オーナー依頼)、返答は枠なしの Markdown にする(2026-12-08 オーナー決定。左右に分けた吹き出しと幅 720 の上限はやめた)。文字はエディタの文字サイズ + 4(既定 16pt、入力欄も同じ)で、⌘= / ⌘- / ⌘0 はほかのペインと同じくこのペインだけの文字サイズを変える(2026-12-09 オーナー依頼)。地は `#23272e`(エディタの `canvas` より一段暗い)。上の行は場所と「…」だけ。
    いま何をしているか(「考えています」・tool 名・「書いています」と経過時間、止まった)は最後の返答の下、次の返答が出る位置に 1 行で出す(2026-12-05 オーナー依頼。
    待機中と権限確認のカードが出ている間は出さない)。返答は到着順に流れる Markdown(本文は `textPrimary`、インラインコードは本文の 0.9 倍の等幅で `code` の色)、tool 呼び出しは「N つ読み、M つ書き換え」の枠なしの 1 行に畳む、thinking は
    「途中経過」に畳む。主ボタンは白。下の入力欄は Return で送信、
    Shift+Return で改行、IME の変換中の Return は確定だけで送信しない。作業中に送ると「終わったら送る」として入力欄の上に置き、
    そのターンが終わると次の依頼として送る(続けて送ると 1 つにまとめる。✕・停止・process の終了では入力欄に戻す)。実行中は停止ボタン・Esc(変換中を除く)・Ctrl+C が
    `interrupt` の control request を送り、実行中でない Ctrl+C は入力欄を空にする(CLI と同じ操作感)。
  - 入力欄の下の一列に、添付・モード・文脈・モデルと effort・送信 / 停止を常に出す(Design canvas の `ChatComposer`)。モードは
    毎回聞く(`manual`)/ 編集は任せる(`acceptEdits`)/ 自動(`auto`)/ 計画だけ(`plan`)の 4 つで、⇧⇥ でこの順に回す。起動時は
    `--permission-mode`、途中は `set_permission_mode` で、利用者が選んだときだけ変える(`bypassPermissions` と `dontAsk` は出さない)。
    モデルは `set_model`、effort は `apply_flag_settings` の `effortLevel`(起動時は `--model` / `--effort`)で変え、作業中なら次の
    依頼から効く。文脈は応答のたびに `get_context_usage`(`summary`)の割合を輪で示し、80% 以上は `attention`。押すと内訳と
    「今すぐ要約する」(`/compact` を送る)を出す。新しいチャットも再開したチャットも直前に使ったモード・モデル・effort で起動する
    (Claude Code は過去の会話の effort を返さない)。モデルは系統ごとの「最新」(`opus` などの別名)とバージョン(`Opus 5.5` など)から選び、
    「最新」を選んだときも、実際に動いているバージョンが分かればそれをボタンに出す(2026-12-22 オーナー依頼)。細いペイン(440pt 以下)ではモデル名を短くし ⇧⇥ の表示を消す。
  - 添付: 画像は ⌘V・ドラッグ・＋ でサムネイル付きで添付し(PNG / JPEG / GIF / WebP、TIFF は PNG に変換)、送信時に base64 の
    image content block になる。ファイルとフォルダ(Finder のコピーの ⌘V かドラッグ)は中身を送らず `@<絶対パス>` として本文に
    添える。10 行か 1000 字を超える文字の貼り付けは入力欄に「[貼り付けたテキスト #1 +42 行]」の 1 語として置き、送るときに中身へ戻す(Claude Code と同じ。2026-12-08 オーナー依頼)。エディタで選択中の行があれば「選択中 L–M」を添付の候補に出し(✕ で外す)、`@<絶対パス>#Lm-n` として添える。短い文字の貼り付けは通常どおり。
  - 権限確認(`can_use_tool`)は発言の流れの中のカードに tool 名・入力(command / path / 編集は短い diff)と
    「許可」「拒否」を出し、その button だけが `control_response`(allow は入力をそのまま返す、deny は message 付き)を返す。
    提案があれば「このセッションでは常に許可」で、提案のうち `addRules` / `addDirectories` を destination
    `session` にして返す(`setMode` は採らない)。何も自動では許可せず、答えのないカードは pending のまま残り、
    その間タブ・Mate パネルの行・status bar の「あなた待ち N」とボードの切り替えボタンに入力待ちを出す。process が終わるとカードは取り消し済みになる。
  - 見出しに session id(コピー可)と、「ターミナルで開く」(チャットの process を終え、同じ session を
    `claude --resume` で terminal に開く。既存の resume と同じ承認境界)を置く。
  - 空のチャットは「何をしますか？」の一言と入力欄だけを中央よりやや上に置き、最初の送信で入力欄が下に降りる。
    TUI 専用の操作(`/resume` のピッカー、Esc Esc の巻き戻し、`@` のファイル補完、ステータスライン、mod の UI)は
    チャットでは使えないが、画面に注記は出さない(2026-12-05 オーナー依頼)。モデル・モード・文脈は入力欄の一列で扱う。
    スラッシュコマンドはテキストとして送る。
  - Clair の IDE 連携の環境変数(`CLAUDE_CODE_SSE_PORT` など)はチャットの process に渡さない(diff タブ経由の第二の
    承認経路を作らない)。チャットはペインのタブと Mate パネルに出すが、カード・⌥⌘Y / ⌥⌘N・通知はまだチャットに結びつけていない
- 子 agent の許可プロンプト(Claude Code の「Do you want to proceed?」)には、どこからでも ⌥⌘Y・⌥⌘N で、いちばん古い
  入力待ちのカードに答えられ、送った先のカードは一瞬強調する。⌥⌘N はすぐに Esc(No)を送る。⌥⌘Y は最初の一回では何も送らず、
  右下にそのカードの Project・タイトルと画面の末尾 12 行(何を許可するか)を出し、出ている間にもう一度 ⌥⌘Y を押すと「1」(Claude Code の番号付きの Yes。
  強調中の選択肢によらない)を送る。表示は 15 秒・×・その agent が入力待ちでなくなったときに消える(中身を見ずに承認する癖で、誘導された子への最後の歯止めが形だけにならないように)。キーボードのある会話の依頼が入力待ちならそのカードに答え、⌘] で次の入力待ちの依頼の会話に替える(会話にキーボードがあるときだけ)。同じく会話にキーボードがある間は Slack のように、入力中でも ⌥↑ / ⌥↓ で一覧の上 / 下の依頼を、⌥⇧↑ / ⌥⇧↓ でその向きのいちばん近いあなた待ちか未読の完了を開き(端で止まる。何も開いていなければ ⌥↑ は一番下から)、一覧は開いた依頼まで送る。返信のある既読の依頼の右クリックの「未読にする」で未読の点を戻す(2026-12-16 オーナー依頼)。
  Mate のスレッド・送ったメッセージ・開いた途中経過・入力欄と入れ替わる Mate のターミナルは Motion の時間でふわっと出す(幅や配置は動かさず、描く位置と濃さだけ。閉じるときは動かさない。視差効果を減らす設定では止める)。
  依頼の行はマウスを押した瞬間に選ばれ、スレッドの見出しと入力欄を先に出し、会話は読み終えてから最後の発言の位置で一度に出す(一度開いた会話は Clair が動いている間は持っておき、開き直すと待たずに出す。初めての長い会話は 0.15 秒を超えたら読み込みの印を出す)。2026-12-22 オーナー依頼。
  長い会話は、まず列を埋めるだけの最後の発言を一度に描き、それより前はそのあと少しずつ上に足す(見えている位置は動かさない。全部を一度に描くと、開くたびに 0.3〜0.5 秒画面が止まっていた。2026-12-25 オーナー依頼)。
- `agent.launch sandbox=true`(#75、profile は `claude`、prompt 必須)は子を Docker Sandboxes の microVM で動かす。
  pane の PTY で `sbx diagnose`(失敗ならその出力を表示して exit 1、`sbx` が無ければ exit 127)→
  `sbx create --name clair-<run> claude <cwd>` → `sbx exec -it -w <cwd> clair-<run> claude -p --permission-mode acceptEdits <prompt>`
  を実行し、出力と終了は通常の子と同じく `agent.status` / `output` に出る。prompt はシェルの 1 引数として渡す。
  sandbox から見えるのは cwd(bind mount)だけで、`~/.clair`・`~/.claude`・Clair の IPC socket は見えない。
  Claude の認証は sbx の global secret(sandbox 内で一度 `/login`)で、未ログインなら claude 自身のエラーが出力に残る。
  worktree は `branch=` で Clair が作り(sbx v0.32 に `--branch` はない)、それを workspace にする。
  `agent.close` や ⌘W でペインを閉じると `sbx rm --force` で sandbox を捨てる。worktree は残り、`worktree.remove` で片付ける。
  承認の境界は通常の `agent.launch` と同じ(external)。Project を閉じた・Clair が落ちたなどで残った sandbox は、`agent.sandboxes.prune`(read、AI 可、MCP からも呼べる)で、`sbx ls` の `clair-*` のうち開いているペインの launch に無いものを `sbx rm --force` で消す(`sbx` が無ければ何もしない)。
- Clair は起動時にサイドバーの Mate パネルを開き、ペインは前回の並びを戻す。Mate と IDE の切り替えボタンと ⌃⌘0(`board.toggle`)は無い(ADR-0045 段階 3)。
  Mate([ADR-0044](decisions/0044-mate.md))は Project ごとの担当者で、名前は Project 名のハッシュで英語の短い名前 20 個から自動で振る(clair → Sage。変えられない。同じ名前の Mate がいてもよく、Mate の列・`@` のチップ・候補には Project 名を並べ、`@` は Mate の名前でも Project 名でも引ける。Project なしは「Mate」。2026-12-15 オーナー決定)、
  顔は Project の色(灰色なら Project 名の FNV-1a ハッシュで 5 色から)の角丸の四角(会話のあなたのタイルと同じ形。2026-12-23 オーナー依頼)に目だけを描き、目の形(丸・縦長・横長)も
  Project 名のハッシュで決める。目が状態を言う: 作業中は線(上下に揺れる)、聞いている・承認待ちは開いた目(傾く)、完了は ^ ^ と頬、
  止まったは ×、未着手・待機中は閉じた目(視差効果を減らす設定では動かさない)。Mate は常駐の process ではなく、依頼(カード)ごとに
  `todo.run` の agent が別に動く(依頼 = スレッド = カード 1 枚 = session 1 つ。カードの仕組みは下の TODO と [ADR-0032](decisions/0032-one-agent-per-card.md))。
  一覧に依頼として出すのは Mate への依頼(⌘⇧I で作り `mate: true` を書いたカード)と、`todo.add` で作った TODO(まだ始めていない依頼として「後で見る」に入る。2026-12-24 オーナー決定で、Mate と TODO を別の管理とする 2026-12-15 の決定を置き換えた)。`todo.attach` のカードは出さない。依頼の題は、作った時点では本文の 1 行目(60 字まで)で、送ったあと Clair が裏で `claude -p --model sonnet` に頼んだ 20 字ほどの要約(Claude のチャットのタイトルのように)に付け直す。要約が得られなければ 1 行目のまま(2026-12-17 オーナー依頼)。
  専任の Mate(2026-12-17 オーナー決定): Project に結びつかず、skill を 1 つ持つ Mate。オーナーが `~/.clair/specialists/<名前>.md`(front matter に `skill:`(必須)と `dir:`(働く場所。既定は `~/Projects`))を書くと、Project の Mate のあとに並び、宛先・⌘⇧I の `@`・検索・スレッドで Project の Mate と同じに扱う。名前はファイル名、顔は名前のハッシュ、名前の横は Project 名の代わりに「専任」(宛先の札は「/<skill> の専任 · <dir>」)。依頼のカードは `project: @<名前>` を持ち、`todo.run` は `dir` で起動して最初にその skill に従うよう伝える(`skill:` の無いファイル・消えた専任の依頼は起動しない)。メモは `~/.clair/mate/@<名前>.md`。Clair は専任を同梱せず、頼まれたときだけ動く。
  依頼は右クリックの「アーカイブ」でいつでも(作業中・質問中・止まったものも。2026-12-22 オーナー依頼)、読んだ完了は「すべてアーカイブ」でまとめて、`archived: true` にして一覧から外す。アーカイブした依頼は
  検索と一覧の下端の「過去」(上の Mate パネル)にだけ出て、右クリックかスレッド下端の「アーカイブから戻す」で戻る。開いていたスレッドは
  アーカイブで閉じ、アーカイブ済みのスレッドには送信欄を出さない(2026-12-16 オーナー依頼)。アーカイブ(`todo.update archived=true`、CLI・MCP からも)は、そのカードの agent の
  pane がまだあれば閉じて daemon の shell(Claude Code のセッション)も終わらせる(2026-12-15 オーナー依頼)。
  Mate の agent は起動したらアーカイブするまで動かしたままにし、完了の報告(`result: ok`)でターンを終えても Clair は pane も shell も閉じない(裏で走らせているタスクや通知待ちを巻き添えにせず、次の頼みも同じ session にそのまま届く。2026-12-22 オーナー決定。それまでの、完了したら閉じる 2026-12-17 の決定はやめた)。
  agent が自分で終わっていたときは、次に頼むと `todo.run message=` で同じ会話を開き直す。完了した依頼に続けて頼んでも完了の報告は消さず、作業中の間は「作業中」になる。完了した依頼の agent は、まだ作業中と報告しているものを除き、同じ Project の次の依頼を worktree に回す理由には数えない。
  一覧はセクションに分けない(2026-12-18 オーナー決定。それまでの「頼んでいる・終わった・未読・あなたへ」の 4 つのセクションはやめた):
  見出しで分けない1本の一覧で、最後の動き(`doneAt`、判断シートの `ask.json`、カードのファイルの更新時刻、スレッドであなたが最後に書いた時刻)の新しいものほど上に並べる(上揃え。状態は行の色とアイコンで分かるようにする。2026-12-18 オーナー依頼。返信を送ったスレッドはその場で一番上に上がる、2026-12-21 オーナー依頼)。一覧は下が手前、上が奥で、返信を送った行は縮んで薄くなり、ほかの行の後ろを通って一番上(列の一番後ろ)に並び直す(0.5 秒。もう一番上にあればその場で沈んで戻るだけ。検索・定期の読み直し・ドラッグでの並び替えは動かさない。視差効果を減らす設定では止める。2026-12-24 オーナー依頼)。行の右の時間は最終書き込み(カードか transcript の更新時刻)からの経過で、あなたへの依頼ではあなたが答えずに待たせている時間になる(作業中も同じ。2026-12-17 オーナー依頼)。
  あなたへの依頼(聞いている・確認待ち・止まった(`failed` / `unreported`))の行も枠と面とアイコンを持たず、ほかの行と同じ並びにする(canvas `Main`、2026-12-30 オーナー依頼): 顔・太字のタイトル・右端に経過時間、その下に「<Mate> が質問」「<Mate> が確認待ち」(黄)「止まった」(赤)に続けて問か理由(3 行まで)、単一選択の問の選択肢(推奨はヘルプで示す)、止まった依頼の「再開する」(`todo.run`)をその場に出す(「任せる」は問の「…」)。ほかの行は顔・タイトル・右端に経過時間だけ、2 行目に「Mate の名前 作業中(緑)・未着手 · Project 名(作業中は最後に呼んだ tool、完了は結果と確認)」。面が付くのは開いている行だけ。一覧の顔(agent と過去のチャットの行はそのアイコン)は会話と同じ 32pt で、行の中に 8pt の余白を持つ。未読の依頼には白い点を出し(赤は「止まった」だけに使う)、タイトルも太字にする: 開いていない完了と、最後に開いたあとに返信(スレッドの発言(途中経過は数えない)と Mate の報告・問)が増えた依頼(Slack の未読のスレッド。作業中も含む。あなたへの依頼は色の言葉で示すので点は出さない。2026-12-17 オーナー依頼)。開いている間に増えた返信は既読で、開いた返信の数はこの Mac の設定に最大 500 件。右クリックで TODO・カードのフォルダのファイル(「この依頼のファイル」のサブメニュー)・PR を開き、「Finder で表示」でカードのフォルダを Finder で開き(フォルダが無ければ TODO を選んで出す。2026-12-22 オーナー依頼)、完了でない依頼を「完了にする」(`done: true`。agent がまだ作業中でも、判断シートが開いていてもすぐ完了・既読になる。agent は止めない。続けて頼むと外れる。2026-12-22 オーナー依頼)。
  新しい依頼は一覧の ＋ か ⌘⇧I の頼むバー(下)から頼む。Mate を選ぶと、行頭か空白・改行のあとの `/` でその Project のリポジトリの skill(`.claude/skills/*/SKILL.md` と `.agents/skills`)とユーザーの skill(`~/.claude/skills`、`~/.agents/skills`)を(front matter の `name` と `description`、同じ名前は 1 つでリポジトリ側を優先)名前(無ければ説明)で絞って 8 件まで出し、↑↓ と Return で `/<name> ` を本文に入れる(2026-12-16 オーナー依頼)。
  入力欄(canvas `Main`)は
  スレッドに出るとおりの見た目で書く(WYSIWYG。2026-12-30 オーナー依頼、canvas `Main`。それまでは箱の上端に書式のボタンの帯を置き、`**` などの記号を薄く見せていた): 文は Markdown のままで(Mate に送るのもスレッドに描くのもこれ。規則は `MarkdownEdit`)、太字・斜体・取り消し線・コード・見出し・引用の記号は出さず、`-` は • で、引用は左の線、コードブロックは地の色で示す。書式はキーで付ける: 太字 ⌘B・斜体 ⌘I・取り消し線 ⌘⇧X・リンク ⌘⇧U・番号付きリスト ⌘⇧7・箇条書き ⌘⇧8・引用 ⌘⇧9・コード ⌘⇧C・コードブロック ⌥⌘⇧C(⌘B は文を書いている間だけサイドバーの開閉に勝つ)。Markdown を直に打っても同じ。リンクの宛先とコードブロックの ``` は、カーソルがその中にある間だけ薄く出す。まだ何も書いていない `****` も薄く出す。カーソルは隠れた記号の途中には止まらない: 太字の終わりで打てば太字が続き、→ か ⌘B で外に出る(終わりの空白は外へ出す)。Delete は見えている文字を消し、行頭では引用・見出し・リストの印を一度に外す。記号の片方だけを含む選択を消しても、残りの書式は崩れない。もう一度押すと外れる。リスト・引用の中の Shift+Return は同じ印で次の行を始め、空の項目では印を消してリストを終える。リストの中の Tab / Shift+Tab は字下げを変え、ほかでは欄を移る。IME の変換中の文字は確定するまで文に入れない。書式付きのコピー(ブラウザ・Slack の HTML、Clair の返答などの RTF)は、見出し・リスト・太字・リンク・コード・表を Markdown に戻して貼る(`MarkdownPaste`。2026-12-25 オーナー依頼)。コードのコピー、コードブロックの中への貼り付け、戻すと元の文字や行が欠けるものは、プレーンな文字のまま貼る。HTML は木として読むだけで、描画も画像の取得もしない。
  貼った画像を文の上のトレイに並べ、その下の 1 行に Slack のように「＋」(ファイルを選ぶ。画像は添付、ほかはパスを文に。ヘルプに「⌘V で画像 · ドロップでファイル」)・宛先・文(はじめから 3 行ぶんの高さで、行が増えると 12 行まで欄が伸び、その先は欄の中でスクロールする。ボタンは下に揃う。canvas `Main`、2026-12-16・12-23 オーナー依頼)・モデルと effort(チャットと同じボタン。最後に選んだものをこの Mac に覚え、⌘⇧I も含むすべての依頼と再開の `todo.run model= effort=` に渡す。「既定」は Claude Code の設定に任せる。2026-12-16 オーナー依頼)・送るボタンを並べる。スレッドの入力欄も同じ形。Return(⌘Return も)か送るボタンで送り、Shift+Return で改行する(⌘⇧I の依頼欄も同じで、行が増えると欄が伸びる。IME の変換中の Return は確定だけ。一度 Slack のように ⌘Return 送信にしたが打ちにくく戻した。2026-12-16 オーナー依頼)。欄の余白をクリックしても文に入る。スレッドを開くとカーソルはその入力欄に入り(会話の列をクリックしても入る。ドラッグ・ダブルクリックで文字を選んだときと、クリックでほかの欄・エディタ・ターミナルにカーソルが移ったときは除く。2026-12-17 オーナー依頼)、書きかけの文と画像はスレッドごとに残る(Clair を終えるまで)。送れなかった文は欄に残す。スレッドの Mate が作業中は送るボタンの左に「止める」を出し、押すとその agent に Esc を送って途中で止め、スレッドはすぐ作業中をやめる(最初の返答の前に止めたターンは transcript に中断の行を残さないため。Claude Code は止めた依頼文を入力欄に戻し、次に送った文はその後ろに付いて届くので、スレッドには足した文だけを出す。続けて何度止めても同じ。2026-12-16・12-18・12-24 オーナー依頼)。`!` で始めた文は Claude Code の bash モードのコマンドとして送る(`!` は貼り付けでは bash モードにならないので、`!` をキーとして打ってから残りを送る。`agent.send` も同じ。2026-12-17 オーナー依頼)。日本語入力の全角の `！` で始めても同じ。`!` のコマンドは今の作業を止めず、Claude Code の手が空いてから 1 つずつ打ち(待つ間は「<Mate> の手が空いたらコマンドを実行します」。あとから送ったふつうの文が先に届く)、入力欄に戻された依頼文があれば ⌃S で退避してから打つ。Claude Code が終わっていれば、会話を再開してから打つ(2026-12-24 オーナー依頼)。
  スレッドの Mate のターミナルが動いている間は、送るボタンの左の `>_` か ⌘⇧J(会話にキーボードがあるとき)で、入力欄をその場で Mate のターミナルの入力に切り替える(canvas `MateTerminal`。`/` のメニューや選択肢など、入力欄にできない操作のため): 動いているターミナルそのものの下 8 行ほどを出してキーボードを渡し、「戻る」・⌘⇧J・修飾キーなしの Return(IME の変換中を除く)で入力欄に戻る。書きかけの文と画像は残り、ターミナルはペインにもタブ列にも出ない(2026-12-24 オーナー依頼)。
  見出しの検索欄(Esc で消す)はタイトル・本文・カードのフォルダのメモ・note・branch・PR URL・Mate の名前・Project 名の全語一致で、過去の完了とアーカイブも含めて絞る(2026-12-15 オーナー依頼)。
  会話の列は開いた依頼のスレッドで(開くといちばん下を見せる)、Slack のメッセージのように、32pt の顔(あなたは頭文字)・名前・時刻の下に本文を置き、同じ人が続く発言は名前を繰り返さない。
  会話は読む面なので、chrome と sidebar の文字(14 / 13)ではなく会話専用の段で描く(チャットペインも同じ。2026-12-24 オーナー依頼: ほかの AI チャットより文字もボタンの余白も小さかった): 発言・問・結果・入力欄は 16pt(行間は文字の 0.5 倍を足す)、補足・表の値・ボタンは 14pt、時刻・札・注記は 13pt。会話の中の押すものは高さ 32pt、一覧の行と通知の中のものは 24pt。一覧の文字はほかの sidebar のパネルと同じ 14 / 13。
  見出し(高さ 48 の 1 行に 16pt のタイトル・薄い「<Mate> · <Project>」・×だけ。branch と依頼・完了の時刻はヘルプに入れる。canvas `Main`)、依頼(カードの本文)、Mate の発言
  (作業中は最後に「進めています」と、あなたが最後に書いてからの時間・いま使っている道具(「plan.md を書いています」、押すとここまでの途中経過)、聞いているときは今の問を会話の中で答えきる(2026-12-16 オーナー決定。判断シートはここだけ)。シートは発言と一緒には流れず、入力欄のすぐ上に固定する(canvas `MateQuestion`、2026-12-24 オーナー依頼): 見出しから入力欄までの 75%(低い列では 300pt)までの高さで、収まらない分は問とボタンの間だけをスクロールし、下端をぼかして続きを示す。記述式の問と「自分の答え」の答えの欄はボタンの上に置き、スクロールしない。問の行を押すと 1 行に折りたたみ、もう一度押すと開く(たたんでいる間は ⌘↩ で決められない。次の問と書き直した問は開いて出る)。中身は、問(2 問以上なら「i / N」)・`context` と `impact`・「経緯: 」と `background`・問の資料(押すと
  添付と同じく会話の隣に開く)・選択肢(単一は 1 つ、複数は複数選ぶ。`detail`・推奨と推奨の理由・見た目があれば開くボタン)・
  補足(任意。回答の `notes`。記述の問はこの欄が答え)・その問のやり取り(相談中は「<Mate> の返事を待っています」)・
  「質問する」(その場に欄を開き `ask.consult` で送る。Return で送り、この欄と答え・補足の欄は Shift+Return で改行。2026-12-17 オーナー依頼)・「…」の中の「突き返す」(同じ欄に任意の理由を書いて `ask.return` で送り、問は書き直し中になる)・同じ「…」の「任せる」・「見送る」(`ask.dismiss`。シートを答えずに片付け、Mate には何も送らない。2026-12-21 オーナー依頼)・「これで決める ⌘↩」。完了・止まったは報告のカード(canvas `MateDone`: 緑の「完了の報告」か赤の「止まった」の帯、太字の結果、「確認・成果物・残り」の表、
  `ci` の色の点つきの「PR #N · CI 通過」の札、その回のファイルで)。聞いている間は、問が名前を挙げたファイルも最後の発言の下に出す)、下の入力欄。添付はカードのフォルダの research / plan / review / decisions、agent が置いたほかのファイル
  (ページ・画像・メモのほか、流してほしい SQL などの資料も。`ask.json`・あなたが貼った `image-N`・隠しファイル・フォルダは除く。2026-12-16 オーナー依頼)と、`output` がファイルの絶対パスならそれで、
  それを作った回(依頼、またはあなたの返信から次の返信まで。ファイルの更新時刻で決める)の Mate の最後の発言・報告の下に出す(canvas `MateDone`、2026-12-22 オーナー依頼。それまでは全部を最後にまとめて並べ、何往復もすると画面を埋めた)。
  出すのは主なものだけ: その発言に名前が出てくるファイル(3 つまで。ほかの回のものでも)、名前が出てこなければその回のもの全部(3 つまでのとき)か、いちばん新しい 1 つ。末尾の番号だけが違う前の版は数えない。残りは「ほかのファイル N 件」に畳み、押すと 1 行ずつ出る。
  画像は中身をその場に(360×260pt まで)、ほかは種類の色のアイコンと名前・種類のカードで出す。画像と同じ名前の元のファイル(`plan.png` と `plan.drawio`。Markdown と HTML は除く)は 1 つにまとめ、「PNG · DRAWIO」のそれぞれを押せる。
  入力欄のすぐ上の 1 行に、左に状態の言葉、右に「ファイル N」・「サブエージェント N」・「文脈 N」・「ターミナル」を、アイコンも札も使わず言葉だけで置く(canvas `Main`、2026-12-28 オーナー依頼: 見るのは最後の返信と入力欄で、上はあまり見ない。それまでは見出しにあった)。判断シートはこの行の上に出す。入力欄をターミナルの入力に替えている間も、アーカイブ済みでも出す。
  この行の「ファイル N」は、すべてのファイルを頼んだ言葉ごとに新しい順で並べた一覧と「Finder で表示」を開く。
  ファイルを押すと会話の隣のペインに、種類で決まる開き方(下の `mate.preview`)で開く(× で閉じる。プレビューでは、HTML は HTML プレビューと同じ制限の WebView、画像は全体が入る大きさ(原寸まで。クリック・スライダーで拡大)、
  Markdown は描画し、ほかのテキストはそのまま等幅で出す。右上の鉛筆で「エディタで開く」。2026-12-15 オーナー依頼)。完了の報告と判断シートは、出した時刻の位置に会話の間に置き、その後の発言はその下に続く。
  同じ行の「182k」は会話の文脈の量(Claude Code の記録の最後の応答のトークン数。窓の大きさは記録から確かには分からないので割合は出さない。30 万以上は `attention`。応答がまだ無ければ出さない)で、
  押すと「今すぐ要約する」を出す(canvas `MateContext`、2026-12-24 オーナー依頼)。要約は `/compact` を `agent.send` でそのターミナルに打つ(返信の経路は使わないので、Esc を送らず、完了も取り消さない)。Mate が待機中のときだけ押せ、作業中・
  実行の許可を聞いている間・動いていないときは理由を添えて押せなくする。要約中は量の代わりに「要約中」を出し、記録に `/compact` が書かれたら(長くても 5 分で)量に戻す。会話には「/compact」だけを残し、Claude Code の「Compacted …」の出力は出さない。押さなくても、一杯に近づくと Claude Code が自動で要約する。
  入力欄は agent が動いていれば `agent.send` でそのターミナルに送り(作業中・実行の許可を聞いている間は先に Esc でそのターンを止め、返答の途中でもすぐ読ませる。2026-12-16 オーナー依頼。Esc と同時に貼ると届かないので 0.4 秒おいて送る。`agent.send` はペイン番号ではなく key でそのペインに貼り、0.2 秒あとに Return を押し、何も受け取らなければ失敗を返す)、動いていなければ(pane の Claude Code が終了していれば動いていないとする)カードの本文に追記して `todo.run message=` で同じ会話を再開して
  次のメッセージとして渡す。貼れただけでは届いたとみなさず、送った文が会話の記録に出るまで 2 秒ごとに確かめ(どの画面にいても続ける)、読まれる前にその shell が終わったら(画面に出ていない pane の終了は通知が来ないので daemon に聞く)、まだ読まれていない文をまとめて同じ手順で会話を再開して渡す。
  呼び戻すのは 1 つの文につき 1 回で、それでも読まれずに終われば、文をカードの本文に残して知らせる(2026-12-22 オーナー報告: 裏のターミナルが終了して送った文が消えた)。送ったメッセージは記録に出るまで、薄くして「<Mate> に届けました。今の作業を止めて読みます」(再開するときは
  「<Mate> を呼び戻して渡しています」)を添えてすぐに出す。会話が再開されて session が変わっても、新しい記録を読むまで前の会話を出したままにする。
  Mate の agent のターミナルは裏で動かし、ペインにもタブにも出さない(2026-12-23 オーナー依頼)。Mate の agent が `agent.launch` で起動した子も裏で動き、Mate パネルの agent の行から開ける。
  「ターミナルで開く」(`pane.focus`)を押したときだけ、ペインに出す(左の選択は変わらない): ターミナル・プレビュー・エディタ・ほかのペインの順に最初にあるものへ重ね、ペインが何も無ければ会話の右に開く。⌘W か × で裏に戻り、agent は動き続ける(終わっていれば閉じる)。agent が終わって無くなっていれば `todo.run` で会話を開き直してから出す。起動したときに依頼を自動では開かない。
  一覧か会話が画面にある間、`~/.clair/todo` の変更をその場で(FSEvents)読み直し、取りこぼしと時刻のために 2 秒ごとにも読む。あなたの操作より前に始まった読み直しは捨て、古い一覧に戻さない。
  一覧の時間・未読・並びは、1 秒ごとに各 session の記録の増えた分だけを読んで更新し、数えた結果は Clair が動いている間は一覧を閉じても保つ(2026-12-22 オーナー依頼。それまでは 5 秒ごとに変わった記録を全文読み直し、全部読み終わるまで出なかった)。スレッドは依頼のあとに、カードの session の Claude Code の記録
  (`~/.claude/projects/*/<session>.jsonl`。変わったときだけ 2 秒ごとに読み直す)から Mate の発言とあなたの返信を順に描く。発言は文章だけで、
  ツール・考え中・Claude Code が読み込んだ skill(`[Skill loaded]`)は、作業の途中でも発言にせず、それで出た発言・報告の時刻の横の「N 分の作業」にたたむ(押すと開く。canvas `Main`、2026-12-22 オーナー依頼。それまでは「途中経過 N 件」の札が 1 行ずつ挟まった)。
  判断シートのやり取りは会話に出さない(2026-12-24 オーナー依頼。問も答えもシートと `decisions.md` にある): Clair がペインに入力した `[判断シートの回答]`・`[判断シートの相談]`・`[判断シートの差し戻し]` の行は除き(あなたの文と一緒に届いたときは文だけを出す)、`ask.post` / `ask.reply` の直後の Mate の発言(「聞きました」)と、回答のあと道具を使わずに次の回答を待つ発言は「N 分の作業」にたたむ(問を出しただけなら行ごと出さず、次の作業にまとめる)。`mate.thread` はそのまま返す。
  状態を表す顔は見出し・報告・「進めています」だけで、過ぎた発言の顔は待機中のまま変えない(前の発言まで作業中や完了の顔になっていた。2026-12-22 オーナー依頼)。
  結果・確認・成果物・未了の行だけの Mate の発言(ハーネスの 4 行の完了報告)は、✓ と太字の結果、確認・成果物・残りの行で描く(枠は付けず、枠のある報告は最新の 1 つだけにする)。成果物がファイルの名前だけなら行にせず、ファイルそのものを下に出す(完了の報告も同じ)。完了の報告と同じ回のその発言は、報告と同じことなので出さない(2026-12-17 オーナー依頼。前の回のものは残す)。
  発言は切らずに全文を出す(2026-12-16 オーナー依頼。以前の 140 字で切る「続きを表示」はやめた)。依頼の本文・Mate の発言・あなたの返信は Markdown として描く(見出し・箇条書き・`コード`・コードブロック・表。チャットペインと同じ描き方。画像は読み込まない。2026-12-16 オーナー依頼。コードブロックの長い行は横にはみ出さず折り返して全文を見せる。2026-12-21 オーナー依頼)。発言・返信・依頼の本文・完了の報告は、ポインタを載せると右上に出るボタンで丸ごと Markdown のままコピーできる(canvas `Main`、2026-12-25 オーナー依頼。ドラッグでの選択は段落ごと)。Mate の発言・完了の報告(結果・確認・成果物・残り)・判断シートの経緯のリンクと URL は押せる: http / https / mailto は既定のブラウザで、ファイルへのリンク(絶対パス、または Mate の作業場所(`worktree`、無ければ Project のフォルダ)からの相対パス。`#L12` か末尾の `:12` で行)は Clair で開き、それ以外(ほかの scheme、無いファイル)は何もしない(2026-12-17 オーナー依頼)。Mate への 140 字の目安は、Markdown の装飾を 1 つ使うごとに 50 字ずつ増える(目安で、超えても切らない。2026-12-16 オーナー決定)。
  agent がターミナルで実行の許可を聞いているとき(判断シートは無い)は、画面の最後の 12 行(1 秒ごと)と「拒否」(Esc)・
  「ターミナルで開く」・「許可」(はい)を出す。
- 画面は 1 つで、Mate の画面と IDE の切り替えは無い([ADR-0045](decisions/0045-one-screen.md)、2026-12-22 オーナー決定)。依頼の一覧はサイドバーの Mate パネル、会話はサイドバーとペインの間の列に出す。
  会話の列はウインドウに 1 つだけで、ペインではない(2026-12-24 オーナー決定)。分割・重ねる・移動・最大化の対象にならず、タブにもならないので、右のペインの並びに混ざらない。左のリポジトリを替えても、会話も右のペインも替わらない。
  `mate.open path=`(read、AI 不可)は、どの Project の Mate の依頼でも、列の中身をその依頼に替えてキーボードを移す。Project は切り替えない。中身はスレッドの見出し・返信・判断シート・報告で、画像は列の幅に合わせて縮む。
  会話ごとに、離れたときに右のペインで前に出ていたタブ(プレビュー・エディタのファイル・差分・ターミナル)を覚え、その会話へ戻ると、まだ開いているものを前に出す(ペインが横スクロールしているときは見える位置まで動かす。2026-12-24 オーナー依頼)。閉じたものは開き直さず、
  覚えているものが無い会話(右を変えずに通り過ぎただけのものも)では右をそのままにする。表示中の会話をもう一度押しても右は変わらない。覚えた内容は workspace と一緒に保存する。
  × か ⌘W(`mate.close`)で閉じ、⌘⇧T で開き直す。会話にキーボードがある間の ⌘W は会話だけを閉じ、`pane.close` は何もしない(隣の terminal を終わらせない)。開いていた会話は workspace と一緒に保存する。
  幅は右端のドラッグで変え(既定 530pt、下限は 280pt のカード。この Mac に覚える)、窓が狭いときはペイン 1 枚ぶんまで譲る。ホーム画面しか無いときは会話が全幅になり、ペインを最大化している間とコードレビューの間は隠れる。
  `pane.focusNext` / `pane.focusPrevious` は会話を一番左の 1 枚として渡る。会話で ⌘D を押すと、すぐ右にターミナルを開く。ファイルを開く操作は会話からキーボードを奪わず、ペインへ移る操作(クリック・タブを選ぶ・ターミナルや差分を開くなど)で移る。
  開く入口は、サイドバーの Mate パネル、⌘⇧I の「頼んでスレッドを開く」・「最近の依頼」、「<Mate> が受けました」の「Mate で見る」。
  会話から開くファイル(`mate.preview path= [edit=] [focus=]`、read、AI 不可。`edit=true` はエディタの入力モード、`edit=false` はプレビュー。省くと種類で決め、HTML・SVG・画像など文字でないものはプレビュー、ほかの文字のファイルは Markdown も入力モード。2026-12-23 オーナー決定)は、プレビュー・エディタ・ほかのペインの順に最初にあるものへ重ね、ペインが何も無ければ会話の右に開く。
  Mate の依頼の agent(カードの `agent` が呼び出し元の terminal)が開くもの — `clair open` / `file.open`・`clair preview` / `file.preview`・`tool.add`・`tool.open` — は、承認(`file.preview` などの承認カード)を通ったあと、
  その依頼の会話の隣に同じ置き方で出す。会話が画面に無ければ、その会話を開いたときに出る(Clair が動いている間だけ待つ)。どちらも左の選択・会話・キーボードのあるペインは変えない(`focus=false`。`tool.add` は HTML ツールへの追加も行う。`clair open --wait` は待つためのタブが要るのでふつうに開く。2026-12-17 オーナー依頼)。
  `file.open` は `mode=edit|preview` で開き方を選べ、省くと上の種類の既定になる(`line=` を付けたものは入力モード)。上司に入力を求めるファイルは種類によらず必ず `mode=edit` で開く(2026-12-23 オーナー決定。`clair open --wait` は常に入力モードで、`mode=preview` とは併用できない)。
  入力モードはエディタのタブ(Markdown はコード表示)で、`file.preview`・`tool.*` はプレビューで出す。HTML をプレビューで開く `file.open` は `file.preview` として扱い、同じ承認カードを通す(ページの JavaScript が動くため)。開いたペインはふつうのペインで、ほかの会話に替えても閉じない(前に出るタブは上のとおり会話ごとに替わる)。
  スレッドの添付は Mate の作業中も出す(2026-12-18 オーナー依頼。今の回のものは「進めています」の行、前の回のものはその返信の下)。
- ⌘⇧I(`mate.ask`、read・AI 不可)はどの画面からでも頼むバーをウインドウの中央に開く(2026-12-23 オーナー依頼)。開いている間キーボードは入力欄にあり、Tab や後ろの画面の動きで後ろの検索欄・エディタ・ターミナルへ移らない(2026-12-25 オーナー依頼)。先頭に Mate か Project の名前を打つと Mate の一覧(開いている
  Project の Mate が先頭、名前で絞る、↑↓ と Return で選ぶ)を出し(`@` は無くてよい。無しは名前の先頭からの一致で、空白のあとは名前全体が一致したときだけ。`@` を付けると名前の途中でも引け、合う Mate がいなければそう出す。2026-12-24 オーナー依頼)、Mate を選ばないと送れない。何も打っていなければ Mate のチップと
  最近の依頼(完了と未着手を除く 3 件。押すとそのスレッド)を出す。Mate を選ぶと、今のファイルで選んでいる行(既定で添える)と
  今のファイル(既定で添えない)を添えられる。Return で、最初の行(60 字まで)をタイトル、全文と添えたもの(パスと行、選んだテキスト)を
  本文にしたカードをその Project に作って `todo.run` で agent を起動し、画面はそのまま、右下に「<Mate> が受けました」(8 秒、
  「Mate で見る」・「取り消す」= agent の pane を閉じてカードをゴミ箱へ)を出す。⌘⇧Return は頼んでその会話を開く。書きかけの文と Mate は、送るまでこの Mac に覚える。
  `/` の skill の候補はスレッドの入力欄と同じ。空の欄の Delete で選んだ Mate を外し、Esc で閉じる。進め方(承認のモード)とターミナルの出力を添えるのは未実装。
  バーとスレッドの入力欄は、⌘V の画像(PNG・JPEG・TIFF は PNG に)と Finder でコピーした・落としたファイルを受ける。画像は × 付きの
  サムネイル(高さ 120pt、縦横比を保ち幅は高さの半分〜2 倍。並びきらなければ横にスクロール。2026-12-18 オーナー依頼)で待ち、送るときにカードのフォルダへ `image-N.png` / `.jpg` で保存して「添付画像: <パス>」の行を依頼に足す
  (agent はパスから読む)。画像でないファイルはパスを入力欄に足す。
- 使用状況は設定の一覧か palette から、ウインドウの中央に浮かぶモーダルで開く(2026-12-23 オーナー依頼。それまではエディタのタブ)。
  幅 888pt・高さは窓の上下 40pt を残して 860pt まで。後ろを黒 32% で暗くし、入力を受けない。Esc・✕・外側を押すと閉じる。
  見出しと「再集計」は固定で、中だけがスクロールする。ユーザーが送信した依頼・追記を 1 件として集計する。
  アクティビティ(今日・直近 7 日と前週比・連続日数・よく使う時間帯、直近 1 年の
  日別 activity calendar とエージェント別の絞り込み、曜日ごとの時間帯別の
  折れ線、今月と先月の累積、
  Project ごとの依頼と自分のコミット数)、待ち時間と並列(依頼から次の依頼前の最後の
  返答までを 1 件とし 30 分で打ち切る待ち時間の分布、同時に動いたエージェント数)、
  ランキング(エージェント別・モデル別・費用の大きいセッション。セッションは
  チャット履歴と同じ承認境界で再開できる)を示す。グラフはカードごとのアクセント色
  (カラースキームの青・紫・橙・琥珀。活動量の calendar とヒートマップは緑の濃淡 10 段階で、段はその表の非ゼロ件数の 10 分位で相対的に決める。
  費用上位 3 件の順位は金・銀・銅)で塗り、頑張りが目に見えるようにする
  (2026-11-24 オーナー依頼)。エージェントはアイコンで区別する。コミット数は Git の読み取りだけで数え、Git で
  ない Project はそう示す。使用費用は取得可能な token/model 情報から推定し、実際の
  請求額と区別して表示する。欠損分をゼロ扱いしない(料金の分からないモデルは
  「算出不可」とし、合計や割合に入れない)
- editor / terminal / diff を同じ tab group へ置ける任意 split
- diff タブは editor pane の中に表示する(pane 領域全体を覆わない)。表示するのは現在の editor(分割時はファイルを固定して
  いない editor)で、terminal / preview / graph など他の pane は並んだまま操作できる。editor pane が無ければ pane 領域の左端に戻す。
  terminal など editor 以外の pane にフォーカスしても diff は残る(別の分割 editor にフォーカスすると、その editor が現在の
  editor になりファイル表示に戻る。diff タブは残る)。diff を表示中の editor での ⌘W はその diff タブを閉じる
- 開いたファイル 1 つがエディタのペイン 1 枚で、ターミナル・プレビューのペインと同じに扱う(2026-12-07 オーナー依頼)。ファイルを
  開く(explorer・Quick Open・定義へ移動・agent / CLI の `file.open` など、どの入口でも)と、そのファイルのエディタがあればそれを
  前に出し、無ければ現在のエディタに新しいエディタとして重ねて開く。エディタが 1 枚も無いときだけペインの左端に、隣の列 1 本ぶんの幅(列が n 本なら 1/(n+1)。2026-12-15 オーナー依頼)で開く(エディタで唯一の
  違い)。フォーカスは動かさない(エディタにフォーカスがあったときだけ開いたエディタへ移す)。フォーカス中の editor がアクティブ
  タブで、ファイルのタブを選ぶとそのファイルのエディタにフォーカスする(エディタが無ければ重ねて開く)。ファイルの
  タブを editor へドラッグすると、そのファイルのエディタをカーソルに近い上下左右へ動かす(`tab.split`。エディタの無い
  タブなら新しく開く)。⌘D / ⌘⇧D は同じファイルの写しを開き、写しを閉じてもタブは残る。タブを閉じるとそのファイルの
  エディタも閉じ、エディタのペインを閉じる(× や ⌘W)とそのファイルのタブも閉じる(未保存なら確認)。最後の 1 枚のエディタは
  閉じずに次のタブかホーム画面を表示する
- pane の focus、移動、close、最大化、幅/高さ/全体均等(均等は同じ軸に並ぶ pane を等分する。設定 `autoEqualize`
  が on なら分割・close のたびに自動で均等化する。設定 `focusExpand` が on ならフォーカス移動のたびに、フォーカスした
  pane が並ぶ向きの `focusExpandRatio`(50〜90%、既定 60%)を占め、他の pane が残りを等分する。どちらも既定は off。pane の境界線のダブルクリックは全体均等)
- パネルと pane の境界(sidebar・会話の列・pane・commit graph)のドラッグ中は、動かす先を示す線だけを動かし、
  大きさは離したときに一度だけ変える(動かすたびにスレッド・editor・terminal を組み直して重かった。2026-12-22 オーナー依頼)
- ⌘⇧T(`tab.reopenClosed`)は閉じたタブだけでなく閉じた pane も表示していたもので開き直す(2026-12-05 オーナー依頼): プレビュー
  (Markdown / CSV / HTML / HTML ツール)はそのファイルで、分割 editor はそのファイルの分割で、diff はその diff タブで、terminal は
  動いていた対話 agent の会話を resume して(`claude --resume` など。agent が報告した session、報告の無い手起動の Claude Code は
  その process の session。分からなければ新しい shell)、チャットはその会話のペインで(利用者の ⌘⇧T ならそのまま再開。
  agent の `tab.reopenClosed` はペインだけを戻し、再開はペインの開始ボタン。ADR-0036)
- 横に並ぶ pane の数 × 280pt(と間の余白)より pane 領域が狭いときは、pane を潰さずその幅に保ち、pane 領域を横スクロールで
  見せる(2026-12-04 オーナー依頼)。比率はその幅に対してかかり、横スクロール中はどの pane も 280pt を下回らないところまで
  比率を寄せる(保存した比率は変えず、幅が足りれば元に戻る。2026-12-11 オーナー依頼)。最大化中は 1 枚として数える。横スクロールバーは出さず、
  pane 領域の右上の窓の端にポインタを寄せると右からつまみが出て、クリックで pane の配置図(ミニマップ)が開く。図の上の
  ドラッグ・クリック・ホイール/スワイプで横に動き、操作が止まると右へ引っ込む(canvas「ペインの横移動(ミニマップ)」、
  2026-12-07 オーナー依頼)
- ペインは重ねられる([ADR-0039](decisions/0039-stacked-panes.md)、2026-12-05 オーナー依頼)。重ねた枠はヘッダーがタブの列になり
  (canvas「ペインの重ね — ペイン内タブ」)、選んだタブのペインだけを描く。種類は問わない(ターミナル・agent・チャット・プレビュー・
  コミットグラフ・エディタ)。重ねてもペインの id・ターミナル session は変わらず、重ねたペインへのフォーカスはそのタブを選ぶ。
  ペインを別のペインの中央(どの端からも 25% より内側)へドロップすると重なり、端に近いところは従来どおり分割して移動、ヘッダーへの
  ドロップは入れ替え。重なりのタブを同じ重なりのほかのタブへ落とすとその位置へ並べ替え、タブの列の空きへ落とすと末尾へ(選択中のタブは変えない。2026-12-14 オーナー依頼)。タブはそのペインのつまみで、閉じるは選択中とホバー中のタブにだけ出る。⌃⌘S(`pane.stack`)はフォーカス中の
  ペインが重なっていれば外して横へ(最初のタブは左、ほかは右)、1 枚なら直前のペインに重ねる(最初のペインは次のペインを取り込む)。
  `pane.stack id target` は `id` を `target` の枠に重ねる(同じ重なりにいれば `target` の位置へ並べ替える。CLI・MCP、write)。⌃⌘D(`pane.splitStacked`)は ⌘D と同じ新しいペインをフォーカス中のペインの枠に重ねて開く(2026-12-09 オーナー依頼)。⌥⌘→ / ⌥⌘← で重なりの中を切り替える。ほかのペインを閉じる・
  フォーカスを移すなどの操作は重なりの選択タブを変えない(閉じた後のフォーカスは同じ重なりか、見えている直前のペインへ。
  `pane.focusNext` / `pane.focusPrevious` は重なりを選択中のタブ 1 枚として渡る。2026-12-07 オーナー報告: 末尾のタブに切り替わった)。分割・移動の
  対象が重ねたペインなら重なり全体の枠を分割し、閉じて 1 枚になった重なりは普通のペインに戻る
- エディタのペインもほかのペインと同じヘッダー(ファイル名・つまみ・閉じる)を持ち、移動・重ね・入れ替え・閉じるができる
  (2026-12-07 オーナー依頼)。パンくずはヘッダーの下に出す。重なりのタブは自分の枠の上下左右にもドロップでき、重なりから外して
  その向きに分割する(中央は何もしない)。ホーム画面・diff・ファイルブラウザなどファイルでないタブを表示中のエディタは自分の
  見た目のままでヘッダーを持たない
- ターミナルのペインのヘッダーかタブを右クリックすると、題の下にそのターミナルの key(`root#pane`、
  `agent.output` / `agent.send` が取るもの)を出し、「キーをコピー」でコピーできる(agent に隣のターミナルを読ませるため、
  2026-12-14 オーナー依頼。`terminal.list` は agent 側から同じ key を引く)
- 再起動後の最初の走査でも、ディスクにあるファイルのタブは残す(Project の外のファイル、走査しないフォルダや中身を
  読まない ignored フォルダのファイルを含む。2026-12-07 オーナー報告: 再起動のたびにエディタが消えた)
- Project を一覧に足しても、ペインは変わらない。タブもペインも無い Clair はホーム画面で始める
- 空の editor はファイルを開いていなければコマンドとショートカットの一覧(ホーム画面)を表示し、クリックでそのコマンドを
  実行する。画面に何もないとき(他の pane もないとき)
  だけホーム画面を出し、ファイルがない空の editor は他の pane(terminal・preview・graph)と並ばない: 最後のファイルを
  閉じた、ホーム画面から split や terminal を開いた、などで他の pane があれば空の editor は閉じ(ファイルを開くと左端に
  戻る)、最後の pane を閉じるとホーム画面に戻る。ホーム画面だけのとき ⌘W は ⌘Q と同じく確認付きで Clair を終了する
- file tree、search、Git の sidebar と、pane へ開く補助 view。file tree は対象ファイルを件数で打ち切らずに表示する。出さないのは `.git` と、設定 › 一般 › ワークスペース「除外するファイル」(`filesExclude`、ファイル・フォルダ名の glob をカンマ区切り、既定 `.DS_Store`)に一致するものだけで、`node_modules` や `.build` も他と同じく出す(gitignore 対象なら下記の暗いフォルダ。2026-12-11 オーナー依頼)。Git repository でない root の中にある clone は、その clone の Git で読む(その ignored フォルダも暗いフォルダになる)。gitignore 対象のファイルは暗いグレー(`textMuted`)で表示し、検索・quick open には出さない(ignored フォルダは件数にかかわらず中身を読まず、空の暗いフォルダとして出す。開くとそのときだけ中身を読み込んで並べる。2026-12-01 オーナー依頼、全 ignored フォルダへは 2026-12-07 オーナー依頼)。explorer のファイル・フォルダの右クリック「.gitignore に追加」は root の `.gitignore` に root 基準のパターン(`/data/`、glob 文字はエスケープ)を 1 行足す(Git repository の root 配下で、まだ ignore されていない項目だけ)
- explorer の複数選択: ⌘クリックで行を足し引き、⇧クリックと ⇧↑↓ でアンカーからの範囲を選ぶ(↑↓ は 1 行選択を動かす)。普通のクリックは選択を解いて従来どおり開く / 開閉する。選択内の右クリックは「Agent に送る」(`@パス` をまとめて)・「パスをコピー」(改行区切り)・「選択を解除」。選択は GUI ローカルで、アクティブタブが変わると解ける
- ファイルブラウザ([ADR-0025](decisions/0025-file-browser-and-agent-file-proposals.md)): サイドバーの「…」から、サイドバーに Project(root と追加フォルダ)・よく使う項目・場所(ホーム・デスクトップ・書類・ダウンロード)・開いているブラウザを出し、任意のフォルダを Finder のカラム表示でエディタのタブ(`finder:<絶対パス>`)として開く。⌥⌘B(`finder.open`)と explorer のフォルダの「ファイルブラウザで開く」も同じ。場所はアクティブなブラウザタブをその場所へ動かす(⌘クリックは新しいタブ)。サイドバーの「よく使う項目」には、右クリックの「よく使う項目に追加」か行のドロップでフォルダ・ファイルを登録し、項目の右クリックで外す(全ブラウザタブ共通、設定と一緒に保存、AI 不可)。パスバーはルート `/` から選択中の項目までを出す。並べ替え(名前・変更日・サイズ・種類、昇順 / 降順、フォルダは常に上)はタブごとで、各行に変更日時を出す。行はポインタでハイライトする。フォルダは左から右へ列として開き、列が出たときにその 1 階層だけを読む。ファイルを 1 つ選ぶとプレビュー列(サイズ・更新日・パス・テキストの先頭)を出す。テキストは Clair で、それ以外は既定のアプリか「このアプリケーションで開く」で開く。⌘C / ⌘V はファイル URL の pasteboard(macOS の Finder と共通)、⌘⌫ は確認してゴミ箱、⇧⌘. は隠しファイル、↑↓←→ と ↵ で移動と開く。右クリックは開く系・Agent に送る(複数選択は `@パス` をまとめて)・Agent に整理を頼む・ターミナルにパスを入力(フォルダは cd)・コピー系・名前を変更・ゴミ箱
- HTML ツール([ADR-0033](decisions/0033-html-tools.md)): サイドバーの上の行のハンマーのアイコンでサイドバーに「標準」(Clair 同梱。最初は Terraform Plan Picker)と「マイツール」(`~/.clair/tools` 直下の `.html` / `.htm`)を出す。行のクリックでフォーカス中のペインを分割した新しいペイン(プレビューのペインがあればそれに重ねる)にそのページだけを開き(HTML プレビューと同じ WebView と制限、ソースは出さない。開いていればそのペインへフォーカス)、パネルへドロップした `.html` は `~/.clair/tools` にコピーする(同名は上書き)。マイツールの右クリックは 開く / Finder で表示 / ゴミ箱に入れる。マイツールの行はホバーで右端に × を出し、押すとゴミ箱に入れる。パネル先頭の「一覧を開く」(`tool.gallery`)はエディタに「HTML ツール」タブ(`tools:`、1 つだけ)を開き、全ツールをページのプレビュー(操作できない縮小表示)付きのカードで並べ、ファイル名で絞り込む検索欄を置く。カードのクリック・右クリック・ドロップはパネルの行と同じ。`tool.list`(read、AI 可)/ `tool.add path [open]`(既定で開く)/ `tool.open name`(write、AI 可)は CLI・MCP とも承認カードを通る(設定で外せる。ADR-0027 追記)。
- TODO: Clair は `~/.clair/todo/*.md`(1 TODO = 1 ファイル、front matter に `title` / `priority`(1–3)/ `due`(YYYY-MM-DD、任意)/ `done`、本文は自由なコンテキスト)を TODO プロジェクトとして持つ。TODO はまだ始めていない Mate への依頼として扱う(2026-12-24 オーナー決定): `todo.add` は `mate: true` と `later` を書き、Mate パネルの「後で見る」に「未着手」の依頼として出す。`project` を省くと呼んだ terminal / チャットの Project、それも無ければ `none`。開いて頼む内容を足すとその Mate が始めて一覧に移り、右クリックの「完了にする」(`todo.update done=true`)で「後で見る」から外れる。agent が一度も付いていない TODO は完了と同時に「過去」へ移し(`done=false` で一覧に戻す)、付いていたものは完了として一覧に出す。TODO だけのパネルと activity bar のアイコンは持たない(ADR-0028)。追加・実行は `clair-todo` Agent skill(Clair の Claude Code plugin で `clair-agents` / `clair-preview` と一緒に入る)で Agent が行う。Mate はほかの依頼の会話を `mate.thread path`(read。カードの `path` は `todo.list` で探す。そのカードの session の記録から発言(あなたと Mate の文章)だけを返す。ツール・途中経過は含めない。2026-12-17 オーナー依頼)で読める。Agent はファイルを直接書かず `todo.list [done]` / `todo.add title [priority due body project]` / `todo.update path [title priority done due appendBody]`(CLI/MCP、応答は JSON)で操作する。新しい TODO のファイル名はターミナルと Finder で扱いやすいように、タイトルの英数字の語を小文字にして `-` でつないだもの(5 語・40 字まで)、英数字が無ければ作った日の `YYYY-MM-DD` で、ファイルかカードのフォルダが既にあれば `-2`・`-3`… を付ける。タイトルは front matter の `title` に持つ(2026-12-22 オーナー依頼)。priority は 1–3、due は実在する YYYY-MM-DD、update の path は `~/.clair/todo` 直下の既存 `.md` に限り、不正値はファイルに触れずエラーを返す。Clair 管理外の front matter キーと本文は保持し、list に返す。看板([ADR-0032](decisions/0032-one-agent-per-card.md))のカードもこのファイルで、Clair が書く key は `branch`・`pr`・`agent`(担当 pane の terminal key)・`project`(Project 名、`none` = Project なし)・`result`(`ok` / `failed`)・`note`(1 行)・`doneAt`(`result` を書いた日時)・`session`(担当 agent の provider の session id。agent が hooks で報告すると Clair が書く)・`checked` / `output` / `pending`(完了報告の確認・成果物・未了。`note` が結果。[ADR-0042](decisions/0042-clair-harness.md))・`ci`(Clair が `gh pr view` で読んだ `pr` の状態: `passing` / `failing` / `pending` / `none` / `merged` / `closed`。Clair だけが書き、`pr` を書き直すと消える。ボードを開いているあいだ、マージ・クローズしていない GitHub の PR を 60 秒ごとに読む。`todo.run` は `result` などと一緒に消す)・`mate`(⌘⇧I で Mate に頼んだか `todo.add` で作ったカード。Mate の一覧はこれだけを依頼として出す)・`archived`(一覧から片付けた依頼。`todo.update archived` で書く)・`worktree`(agent が作って記録した作業場所。`ci` が `merged` / `closed` になると Clair が `git worktree remove`(`--force` なし)と `git branch -d` で消して記録を外し、その Project を開いていれば閉じる。変更が残るなど git が断ったものは残し、同梱の skill `clair-sweep`(溜まった worktree・ブランチを、変更が無くマージ済みか PR を閉じたものだけ消す)で片付ける)。以前の `stage` / `lane` / `retry` / `difficulty` は読み込んでも無視し、ファイルには残す。`todo.add` は `project` も取り、`todo.update` はこれらも書ける(`ci` を除く)(`""` で消す。不正な result はエラー、`project` は開いている Project 名か `none`)。agent を起動する入口は AI 不可の `todo.run path [message model effort]`(`model` / `effort` は `agent.launch` に渡して `claude --model` / `--effort` にする。`--resume` にも付ける)(GUI 専用、それ以外の呼び出し元は承認カード)だけで、`project` が無ければ `needsProject` エラー、担当 agent が動いていれば `agentOpen` エラーで何もしない(終了した pane は閉じて起動し直す)。カードの Project(`none` は `~/Projects`)で、worktree を作らず、新しい対話モードの `claude` を承認カードなしで起動し、ターミナルは裏で動かしてペインにもタブにも出さず、いまのペイン・フォーカス・最大化は変えない(2026-12-23 オーナー依頼。中身は会話の見出しの「ターミナルで開く」で見る。開いたときのタブとペインの見出しはその Mate の顔と「<Mate> · <依頼のタイトル>」にし、ふつうの `claude` と見分ける。2026-12-16 オーナー依頼)、launch にカードのパスを記録して `agent` を書き、`result` / `note` / `doneAt` を消す。`session` があれば `--resume` でその会話を続け(`message` があれば Claude Code に次のメッセージとして渡す。復元で同じ会話を後の session に付け替えるときは渡さない)、無ければカードのタイトル・本文・同梱の skill `clair-card`(Clair の Claude Code plugin で入る)に従う指示・判断シートと報告の 1 行・ペインの返答は 1 つ 140 字を目安(Markdown の装飾 1 つごとに 50 字増え、超えてもよい。超える説明はカードのフォルダにファイルで置く)・Project のメモ `~/.clair/mate/<Project>.md`(あれば最初に読み、完了したら次に役立つことを 1〜3 行追記。Project なしは無し)を起動プロンプトにし、同じ Project のほかのカードの agent が動いていれば自分の worktree で作業して `worktree` を記録する指示を足す(ADR-0044)。agent は部下として調査から実装・確認まで工程を分けずに自律的に進め([ADR-0038](decisions/0038-card-agent-as-subordinate.md))、上司(ユーザー)に聞くのは着手前の必要事項と進めながらの判断だけ(判断シート)、成果物はテストや実行で確かめ、大きい変更は別の agent のレビューを通し(軽微なら無し)、git のコードの変更は今のブランチ(main でよい)に commit し、branch・PR は指示されたときだけ作り、push は頼まれたときだけ(worktree は指示されたときだけ。force push はしない。リポジトリの指示が確認を求めればそれに従う。進め方はハーネス、[ADR-0042](decisions/0042-clair-harness.md))。上司の意図を満たしたら `todo update result=ok|failed note=<1行> [pr branch]` で報告し、ペインには結果・確認・成果物・未了の 4 行の完了報告だけを書き、ペインを閉じずに会話を続ける。判断シート([ADR-0030](decisions/0030-decision-sheet.md)、1問ずつは [ADR-0041](decisions/0041-one-question-at-a-time.md)): agent はユーザーに決めてほしいことを文章ではなく `ask.post card questions`(AI 可、承認なし。`questions` は `{title, background, questions:[{id, kind: single|multi|text, prompt, context, impact, html, options:[{id, label, detail, html}], recommended, reason}]}` の JSON、質問は 1–20、`html`(問の資料と選択肢の見た目)はカードのフォルダ(`~/.clair/todo/<名前>/`)の中の既存ファイルに限る)で聞き、ターンを終えて待つ。`background` にはシートに1つ、そもそも何の仕事か・いまどこまで進んだか・なぜこのシートを出したかを書く(上司が依頼の中身を忘れて開いても読めるように)。1問は1つの決めごとで、`prompt` に決めたいこと、`context` になぜいま聞くか、`impact` に決めると何が変わるか、選択肢の `detail` に選ぶとどうなるか、`reason` に推奨の理由を書く。見た目を決める問にだけ、選択肢ごとに実際の見た目(実画面のスクリーンショット png / jpg か、実際のビューを再現した HTML)を `html` に付ける。判断の根拠になるコード・画面・図は問の `html`(資料)に付ける。質問できるのはそのカードの agent だけで、未回答の他の agent のシートは置き換えられない。`html` はカードのフォルダが symlink なら使えない。シートはカードのフォルダの `ask.json` に保存し(再起動しても残る。出し直すと自分の前のシートを置き換える。問ごとの状態とやり取りもここに残る)、上司の番の問(未回答か返事あり)があるあいだカードは `blocked`(あなた待ち)で、答えはその依頼のスレッドの中だけで受ける。IDE の右下の浮遊パネル・status bar の「判断する(N 問)」・`ask.open` はない(2026-12-17 オーナー依頼)。
シートは、仕事相手へのメッセージのように読める([ADR-0041](decisions/0041-one-question-at-a-time.md) 2026-12-15 追記): 全幅の見出し(「N / M 決めた」・見送る・×、問ごとの区切りの進み具合のバー、問の列(答えた・任せた・書き直し中・相談中・返事あり))の下に、幅 440pt の読む列にラベルなしで、件名(`title`、「〇〇の件について」)、「質問です。」と `prompt`(提案を「〜していいですか？」で)、`context` と `impact` を1段落(「〜ためです。決めると〜」)、「経緯: 」と `background`、続けて選択肢と `detail`(推奨の選択肢の下に推奨の理由)・補足・やり取り・ボタン(「これで決める ⌘↩」)。問の資料と選んでいる選択肢の見た目は、添付のように読む列の右の広い側に出す(見た目のある選択肢にポインタを乗せているあいだはその選択肢の見た目を下見として出す)。「これで決める」を押すと、選んだ行と進み具合の区切りが緑になりボタンが「決めました」になる一拍(0.45 秒)を置いてから回答を送り、次の問に移る。資料も見た目も無い問は読む列だけを出す。推奨の選択肢を選んだ状態で開き、画像はその大きさのまま(幅に収まらなければ縮める)、HTML は HTML プレビューと同じ制限の WebView で出す。「これで決める」(`ask.answer card answers [notes] [comment]`、AI 不可。`answers` / `notes` に書いた問だけを答えにし、選択式には任意の補足欄。選択式の選択肢の最後に「自分の答え」(どの選択肢でもない上司の答え)の行があり、選ぶと選択肢は外れ補足欄が答えの欄になり、選択肢なしの `notes` として送って「→ 自分の答え: …」と記録する(2026-12-21 オーナー依頼)。答え・補足・相談の欄は Shift+Return で改行。2026-12-17 オーナー依頼)がその問の回答を検証して記録し、`decisions.md` に日時付きで追記し、質問した terminal(`ask.post` の caller)にその問の `[判断シートの回答] …` の 1 行を入力する。「この問について聞く」(`ask.consult card question text`、AI 不可)は問のやり取りに書き、`[判断シートの相談] …` の 1 行を入力し、その問を相談中にして列の最後に回す。「突き返す」(`ask.return card question reason [delegate]`、AI 不可。理由は「前提が違う」「選択肢が足りない」「何を決めたいか分からない」と自由記述)は問を書き直し中にして列から外し、`[判断シートの差し戻し] …` の 1 行を入力する。「それは任せる(聞かずに決めて)」(`delegate`)は問を任せたとして回答と同じく記録し、`[判断シートの回答] … → 任せる(agent が決める)` を入力する。agent は `ask.reply card question text [revised]`(AI 可、承認なし。質問した agent だけ)で相談に答え(問は返事ありになる)、`revised`(その問の JSON)で問を書き直す(書き直した問は列の最後に戻る)。どの 1 行も、そのペインが無ければ記録だけする。すべての問が答えたか任せたになるとシートは回答済みになる(回答済みのシートは「N 問すべて決めました」と決めたことの一覧を出す)。見出しの「見送る」(`ask.dismiss card`、AI 不可)は、質問したチャットが既に終わって答えても意味がないときに、シートを答えずに見送り済み(`dismissed`)にし、カードの `blocked` を外す。agent のペインにも `decisions.md` にも何も書かない。カードの状態は `idle`(agent が無い)/ `running` / `blocked`(未回答の判断シート、または agent の承認待ち)/ `done`(`result=ok` かチェック済み)/ `failed`(`result=failed` か異常終了)/ `unreported`(報告なしで agent が止まった、または pane が無い)で、完了の列は `doneAt`(無ければファイルの mtime)から設定 `board.doneDays`(既定 7)日以内だけ、古いものは `archived`。検索はタイトル・本文・カードのフォルダの research.md / plan.md / review.md / decisions.md・note・branch・PR URL の全語一致。
- スケジュール(#72): `~/.clair/schedules.json` の各項目は時刻(`HH:MM`)・曜日(`weekdays` / `daily` / `mon,tue,…`)・Project・prompt と、新規ペインの launch profile か既存ペイン `key`(`agent.send`)のどちらか一方を持つ。Clair 起動中だけ、検出 tick(2 秒)で予定時刻から 2 分以内なら実行する(新規ペインは左の選択を変えずに `agent.launch project=` で対象 Project に開く。Project が無い・`agent.send` が失敗したなどで実行できなければ通知を出す。実行できたときも「HH:MM のスケジュールを開始しました」と prompt を通知に出す)。スリープや Clair 停止で逃した回は `catchUp` が true なら復帰時に 1 回だけ実行、false なら飛ばす。`schedule.add` で作った項目はユーザーが作ったものなので承認なしで実行する。ファイルを直接書き換えて増えた・変わった項目は、初回の発火時に承認カードを出し、許可されるまで実行しない(承認は内容ごとに GUI の defaults に記録し、`schedules.json` には持たない)。`schedule.list` は Agent も読めるが、`schedule.add time project prompt [days profile key catchUp]` / `schedule.remove id` は user-only(MCP から不可)。設定 › スケジュールに一覧と削除がある(追加は `schedule.add` のみ。2026-12-17 オーナー依頼)。
- ファイル(macOS の Finder、explorer、ファイルブラウザ、エディタで後ろにあるファイル / ブラウザのタブ)を Clair の terminal にドロップすると、shell-escape した絶対パスを入力する(Return は押さない。前に出ているタブのドラッグはペインを動かす)
- ⌘F はフォーカス中の pane を検索する。editor は開いているファイル内の検索・置換バー(⌥⌘F で置換行を開く。大文字小文字・正規表現、Return / ⇧Return で次 / 前、「すべて置換」は 1 undo 単位)、terminal は scrollback を含む出力の検索(一致の強調と件数は Ghostty が行う)。プレビューはそれぞれの中身の検索(同じバーの検索行だけで置換は無い。大文字小文字を区別しない。Return / ⇧Return で次 / 前の一致へ移り、無ければ「結果なし」。2026-12-15 オーナー依頼): HTML プレビュー(HTML ツールのペインを含む)はページの文字(一致を選んでスクロールする。件数は出さない)、Markdown プレビューは表示している文字(一致をすべて強調し、いまの一致を濃くしてスクロールする)、CSV / TSV の表はセルの中身(一致したセルをすべて強調し、いまの一致のセルを選んでスクロールする)で、Markdown と表は件数を出す。それ以外の pane では Project 全体の検索を開く。ファイル内のシンボルは ⌘⇧O、ワークスペースのシンボルは ⌘T
- Quick Open(⌘P。空欄では最近開いたファイルを新しい順に先頭へ並べる。スペース区切りの語をすべて含むパスに絞り、連続一致・ファイル名一致を上位にする。表示は 200 件まで)、全文検索・置換(入力欄が空のときは一致行を開いた検索語の履歴〔新しい順に 20 件〕を並べ、選ぶと再検索する。結果はファイル別リストとツリー表示〔フォルダ → ファイル → 一致行。フォルダとファイルは折りたためる〕を入力欄のチップで切り替え、選んだ表示を記憶する。↑↓ は画面に出ている一致行を順に移る)、file watcher(監視の届かないファイル〔Project 外の `../`・隠しフォルダ〕も、`file.open` で開き直すと未保存でない限りディスクから読み直す。2026-12-14 オーナー依頼)、⌘K「Open Recent…」(最近開いたファイルを新しい順に開き直す。Compare With… の候補順も同じ記録を使う)
- 変更の一覧は「ステージ済み」と「変更」(未追跡は U の印で見分ける)の 2 つで、1 ファイル 1 行(名前と、薄いフォルダ)。押すボタンは「N 件をコミット」だけを塗り、コミットグラフは下端の「履歴」から開く(canvas `RefineChanges`、2026-12-30)
- diff、stage/unstage、変更の破棄(ボタンと右クリック。「変更」は working tree のみ、「ステージ済み」は HEAD へ戻す、未追跡のファイルは削除。確認必須・AI 不可)、commit、branch/worktree の作成・切替
- 任意の 2 ファイルの比較(file menu で比較対象を選び別ファイルと比較、または ⌘K「Compare With…」でアクティブファイルと選んだファイルを比較。候補は最近開いたファイル順が先頭。diff tab、Git 不要)
- commit graph(branch/merge の履歴を graph で表示する。commit を選ぶと graph は左に残り、右のサイドビューにその commit の全ファイルの diff を 1 本のスクロールで並べる。境界はドラッグで幅を変えられ、✕ で閉じる。2026-12-06 オーナー依頼)
- managed worktree は repository 外の Clair 管理領域へ置く
- branch review は base に対する全差分を、commit 済みと未 commit/untracked に
  分けて表示する
- adoption 前に clean commit を要求し、採用は merge commit で行う
- conflict は merge editor または対象 worktree の agent で解決する。merge editor は Git が unmerged と報告するファイルの editor 上部の競合バーで、caret の位置(またはその次)の競合ブロックを「現在 / 取り込み / 両方」で置き換える(各 1 undo 単位)。前後の競合へ移動でき、「Agent で解決」は Project の agent に依頼文を入力し、競合が無くなると「解決済みにする」(保存して `git add`)が押せる。`worktree.adopt` が競合で中止したときは `worktree.mergeBase` で base を worktree に取り込んで同じ方法で解決する
- diff の変更ブロック単位で stage / unstage できる(`git.stagePatch`。1 ファイルの 1 hunk の patch を `git apply --cached --recount` で index に当てる)
- agent への指示ファイル(Project root の `AGENTS.md` / `CLAUDE.md`、`~/.claude/CLAUDE.md`)を palette から開き、無ければ雛形で作る
- worktree/branch の削除は個別に確認する
- Git なし Project では Git 機能を出さない

## 9. Command、CLI、MCP、通知

- すべての操作を typed Command Registry へ登録する
  ([ADR-0007](decisions/0007-unify-operations-in-a-typed-command-registry.md))
- palette から action、Project、file、symbol へ到達できる。⌘K の各行は名前 1 つ(日本語があれば日本語)とキーで、英語の snake_case のサブコマンド(`clair` と同じ形: `pane split_right`、
  引数を決めた行は `settings set soft_wrap on` / `agent launch claude` のように引数付き)は選んでいる行の右にだけ出し、UI 言語にかかわらず
  それでも検索できる(2026-12-09 オーナー依頼)。CLI はどのコマンドも `clair <サブコマンド> [key=value …]` で呼べる
  (サブコマンドは snake_case だけを受け付け、camelCase や点区切りの ID(`clair pane.splitRight`)は使い方の誤りにする。
  `key=value` の key は camelCase のまま)。command の一覧は registry から生成する [`docs/commands.md`](commands.md)
  (`CommandReferenceTests` が registry とのずれを落とす)
- 設定画面にある各設定(toggle・選択肢・section)と `clair` コマンド / Agent skill の
  インストール・アンインストールは palette からも実行できる
- shortcut は任意 command へユーザーが割り当てられる
- サイドバーの各画面も command で開く(すべて read、AI 不可): `explorer.show`・`finder.open`(ファイルブラウザ)・`tool.showPanel`(HTML ツール)・`git.showChanges`(変更)・`history.showPanel`(Mate の一覧)・`debug.open`。⌘B で隠したサイドバーも出し、ボード画面からは IDE に移る(2026-12-01 オーナー依頼)
- ⌘⇧N(`project.choose`、File ▸ Open Project…)で folder picker を開き、選んだ任意の folder を
  `project.open` で Project として開く。リポジトリの一覧の「フォルダを追加…」も同じ
- ⌘N(`file.new`、File ▸ New File)は VS Code と同じく、ディスクには何も作らず空の `Untitled-N`(N=1,2,…)をタブで開き、
  terminal から押しても editor に focus して(maximize 中もその editor を出す)すぐ打てるようにする。最初の ⌘S で名前を尋ね、
  active file と同じ folder(なければ・ad-hoc file なら Project root)にその名前で書いてから、そのファイルのタブに置き換える
  (取り消せば未保存のまま。再起動では残らない。2026-10-29 オーナー依頼)。explorer の「新しいファイル…」は従来どおり先に名前を尋ねる。SwiftUI 標準の
  New Window は File menu から外し、shortcut も持たない(2026-10-16 オーナー依頼)
- `clair open path:line:column` は file をエディタのタブで開く(`clair open a b …` は各 path を順に開き、最後が active、
  最初の失敗で止まる)。左で選んでいるリポジトリは変わらない。どの Project にも属さない file は(Git repository 内でも)
  Project を作らず、タブだけを開く(explorer には出さない。agent が多数の repository の file を開くため、2026-11-17 オーナー依頼)。
  managed worktree の Project は、別の Project を選んだときにタブ・diff・terminal・チャットが何も無ければ自動で一覧から外れる
- `clair open --wait <path>` は開いたあと、その file のタブが
  閉じられるまで終了しない(`$VISUAL` / git の editor 用。Claude Code の Ctrl+G など)。
  設定の「連携」と palette から `~/.claude/settings.json` の `env.VISUAL` に設定・解除できる。
  他の値が入っていれば上書きせず、読めない settings.json は書き換えない
- Clair の terminal からの `clair open` は承認なしで実行する(Clair を前面には出さない。2026-12-07)。MCP の `file.open` は既に開いている Project 内の file だけを開け、Project を新規作成できない
- MCP の `editor.context` は現在の editor file と選択範囲の位置、明示的に選択された text(最大 16 KiB)を返す。選択内容は workspace に保存しない
- agent 向けの IDE context(すべて AI 可、承認なし)。対象 file は開いている Project 内の既存 file に限り(絶対 path か、呼び出し元の terminal の Project からの相対 path、`..` 不可。Clair の外からは左で選んでいる Project)、それ以外は拒否する
  - `editor.diagnostics [path]`(read): language server が開いている文書(Clair の editor で開いた file)の診断を、1 始まりの行・0 始まりの UTF-16 桁・severity・message で返す。その Project の文書だけで、編集後は表示中と同じ rebase 済みの位置を返す
  - `review.threads [path]`(read): review thread を現在の file 上の行・stale・状態・コメントで返す
  - `review.comment path line [endLine] body`(additive): agent 作者の review thread を追加する。file は変更しない
  - `review.suggest path line [endLine] replacement [body]`(additive): 行 line..endLine を置き換える提案を追加する。その Project の editor buffer の revision に束縛し、適用は利用者が diff で行う(1 undo 単位、未保存)。他の Project の file は拒否する
- ファイルブラウザの AI 連携([ADR-0025](decisions/0025-file-browser-and-agent-file-proposals.md)、すべて AI 可・承認なし):
  - `finder.selection`(read): アクティブなブラウザタブのフォルダと選択中の絶対パス。ブラウザタブがアクティブでなければ拒否する
  - `finder.reveal path`(additive、`clair reveal <path>`): そのファイルを選んだ状態でファイルブラウザに表示する。内容は返さない
  - `finder.propose folder ops`(additive): フォルダ内の `mkdir` / `move` / `rename` / `trash` の提案。パスはフォルダの中に限り、順に実行して元が存在し先が空いていることを検証する。提案だけではディスクは変わらず「整理の提案」タブが開く。ユーザーが操作ごとに選んで適用(ゴミ箱は未チェックで始まり、含むと破壊的)か却下し、agent は `finder.proposal id` か `clair finder.wait id=…` で結果を読む。適用・却下は AI 不可。提案は再起動で消える
- `clair preview <html-path>` は HTML file を開き、JavaScript 対応の preview pane を表示する。preview と HTML ツール(`clair preview` / `clair tool add` / `clair tool open`)は呼び出し元の Clair terminal / chat の Project か、`project=<名前>` で動く。Clair の terminal / chat の外からの呼び出しで `project=` が無ければ拒否する(GUI での操作は左で選んでいる Project)。agent からの呼び出しは左の選択を変えず、focus 中の pane とアクティブなタブも動かさず、Clair を前面に出さない(`file.open` も前面化しない。2026-12-07 オーナー依頼)。その file の preview pane が既にあれば、file も開き直さず focus も動かさずその pane を reload するだけ。新しく開く HTML のプレビュー(`clair preview`・HTML ツール・⌘⇧V)は、プレビューのペインが既にあれば分割せずそのペインに重ねる(ADR-0039 の重なり。2026-12-07 オーナー依頼)。`file.preview`(write、AI 可)は CLI・MCP とも実行前に GUI 承認を求める(設定で外せる。ADR-0027 追記)。`clair-preview` Agent skill は生成した HTML artifact を `clair tool add path=…` で HTML ツールとして見せる方法(と `clair preview`)を Claude / Codex / OpenCode に案内する
- Clair.app は text file とフォルダの document type を宣言し、macOS の「このアプリケーションで
  開く」/既定アプリに設定できる。Finder・Dock アイコンへのドロップから開いた file は `clair open` と同じ経路を通り、
  フォルダは Project として開く(`project.open`)。Finder などからフォルダ / file をサイドバーへ
  ドロップしても同じ経路で開く(2026-12-01 オーナー依頼)。Finder から開いても新しい window は作らず、開いている
  window に開く。window が 1 枚もないとき(Finder からの起動、全 window を閉じた後)だけ 1 枚開く(2026-12-04 オーナー依頼)
- Claude Code の IDE 連携([ADR-0022](decisions/0022-claude-code-ide-integration.md)): Clair は 127.0.0.1 の WebSocket と `~/.claude/ide/<port>.lock` で Claude Code の IDE として振る舞い、Clair の terminal に `CLAUDE_CODE_SSE_PORT` を渡す。選択範囲・開いているファイル・診断を答え、`openDiff` の提案は「提案」diff タブで承認 / 却下するまで応答を保留する(承認すると Claude Code がファイルを書く)。開いている Project の外のファイルの提案は Claude Code 自身の承認に任せる。選択の変化を通知し、⌥⌘K で選択範囲を接続中の Claude Code の入力へ渡す
- 起動中 Clair を操作する CLI を提供する。`clair <command-id> [key=value …]` で registry の任意の command を呼べる
  - 出力契約([ADR-0026](decisions/0026-cli-output-contract.md)): どの呼び出しも stdout に JSON を出す。成功は `{"ok":true,"result":…}`(値を返さない command は `null`)、失敗は `{"ok":false,"error":{"code":…,"message":…}}`。`ok` が true なのは exit 0 のときだけで、exit は 1 command error、2 usage、3 Clair / daemon に届かない。待機の timeout と提案の不適用は exit 1 で、最後の状態を `result` にも入れる。例外は人が読む `help` と `--help` / `-h`、stdout を占有する `attach` と `mcp serve`、成功時に何も出さない `open --wait`。既定は人が読む形で字下げし、stdout が端末で `NO_COLOR` がなければ色を付ける(パイプ先では色なしの有効な JSON)。AI agent と script は `--compact` で色なしの 1 行を受け取る(`attach` / `mcp serve` には効かない)
  - 言語は設定の「言語」に従う(GUI 不要、保存された workspace から読む)。翻訳するのは help と `error.message` で、JSON の key、`error.code`、command id、引数名、risk は翻訳しない。script と agent は `error.code` で分岐する
  - `clair help [prefix]` は CLI に組み込まれた registry の command を引数・risk・user-only(AI 不可)付きで一覧する。GUI 不要
  - GUI が disk の path として読む引数(`project.open` / `project.addFolder` / `project.removeFolder` / `file.open` / `file.isOpen` / `file.preview` / `debug.breakpoint` / `finder.open` / `finder.reveal` の `path`、`finder.propose` の `folder`)は、相対 path なら呼び出し側の cwd で絶対 path にしてから送る。Project 相対の引数(`tab.open`、`review.*` など)はそのまま
  - 一覧(すべて read):`project.list`(AI 可)は各 Project の `name`(他の `project.*` が取る識別子)・path・label・色・追加フォルダと active Project を返す。`agent.list`(AI 可)はすべての Project の agent terminal を key(`root#pane`)・profile・cwd・状態(`running` / `attention` / `blocked` / `done` / `idle` / `exited` と exit code。`blocked` / `done` / `idle` は agent 自身の報告による)・activity・委譲 run か・parent・コンテキスト使用量(`contextTokens` / `contextLimit`。Claude Code は報告された session の JSONL の最新 assistant usage から、取れないものは null)・`subagents`(Claude Code のみ。その session が spawn した subagent の `[{id, type, description, model, finished}]`、無ければ空配列)で返す。委譲 run の状態は `agent.status` と同じく記録された exit を優先する。`agent.history [since] [until] [project]`(AI 可)は閉じたペインを含め、期間(ローカル日付、until を含む、既定は今日)に動いた agent pane の記録を key・project(name)・cwd・profile・activity(先頭の状態記号を除いた最後の意味のある terminal title。ツール名だけの title では上書きしない)・activityState(最新 title の先頭記号)・branch(worktree 起動時)・start / end(UTC ISO 8601、動作中は end が null)・exitCode・endReason(`exited` / `closed` = 動作中にペインを閉じた / `quit` = Clair 終了)・parent・sessionID で返す(値が無いキーも null で返す)。記録は GUI の各ウィンドウが agent 検出の tick(2 秒)ごとに channel の data ディレクトリの `agent-history.json` を読み直して自分のペインを畳み込み(他ウィンドウのペインは終了扱いにしない)、Clair 終了時に開いている記録を確定し、終了から 90 日で消す(#69)。`agent.output`(AI 可)は委譲 run なら記録されたログ、それ以外は呼び出し元の terminal の Project(外からなら左で選んでいる Project)の任意の terminal pane の画面(scrollback 含む)の末尾を返す(agent 同士が互いの作業を読めるように、2026-11-05 オーナー依頼)。`terminal.list`(AI 可)は呼び出し元の terminal の Project(外からなら左で選んでいる Project)の terminal pane を layout 順に、agent の無いシェルも含めて key(`root#pane`)・pane・title(terminal title、無ければ省略)・agent(動いている agent の profile、無ければ省略)・focused で返す(`agent.list` に出ないシェル(dev server やテスト)の出力を `agent.output` で読むため、2026-12-14 オーナー依頼)。`agent.send`(AI 可、write = 承認必須)はどの Project の terminal pane にも文字列を入力して Return を押し、動いている agent に追加の指示を渡す(表示中の pane は surface へ、表示されていない pane(別 Project で headless 起動した看板の列 agent など)は daemon の shell へ key 指定で直接書く。2026-11-18 オーナー依頼)。`debug.status`(他の `debug.*` と同じく AI 不可)は active Project の debug session の phase・error・停止理由・thread・stack frame・変数・breakpoint(adapter の検証結果)・debug console の末尾 50 行を返す
  - `debug.*` の preflight は GUI の live session の phase で判定する(Clair の terminal からの呼び出しを含む)
- `clair mcp serve` の stdio adapter で AI 向け command を公開する
- agent は公式 hooks から `agent.report state=working|blocked|done` で自分の状態を報告できる([ADR-0024](decisions/0024-agent-reported-state.md))。報告元は呼び出した Clair の terminal に限り、承認は不要。exit > 報告 > 未読のベルの順で状態を決め、done は pane に focus すると idle になる。hook が届かないまま残った報告は、Claude Code が自分で書く状態(`~/.claude/sessions/<pid>.json` の `idle` / `busy` / `waiting`)と 2 回続けて(2 秒ごと)食い違えば直す: `idle` なのに working / blocked なら終わった扱い、`busy` なのに blocked なら working(API エラーで終わったターンが作業中のまま残り、terminal で承認しても tool が終わるまで承認待ちのままだった。2026-12-22)。Claude Code 用の hooks は Clair の Claude Code plugin に入れて届ける(後述、[ADR-0043](decisions/0043-claude-code-plugin.md))。報告に provider の session id があれば記録し、Mac の再起動や Clair の終了で daemon がその shell を失った agent pane は、次の起動で前回の会話を resume コマンドで開き直す(shell が生きている pane の command は変えない)。terminal で手で起動した Claude Code も、その process の session を workspace に保存し、shell を失っていれば次の起動でその pane を会話のフォルダで `claude --resume` として開き直す(agent が止まった・pane を閉じた記録は消す。2026-12-07 オーナー依頼)。開き直した agent は起動直後の画面が空のまま残ることがあるため、起動出力が1秒止まった時点で一度だけ terminal サイズを揺らして再描画させる(2026-12-11 オーナー依頼)。対話 agent の起動情報(看板カードの `agent=` が指す pane を含む)は workspace に保存して再起動後も残す。delegated run と concierge は保存しない(タスクを再実行しない)
- Clair の terminal 内の agent は CLI/MCP で子 agent を起動(prompt・worktree 指定)、状態確認、完了待ち、出力回収、pane の close ができる。子 agent 起動と worktree 作成は AI に公開するが `external` risk として GUI 承認を必須にする(オーナーが設定で外した command を除く。[ADR-0027](decisions/0027-agent-auto-approve.md))。terminal 内から来た CLI 呼び出しも AI 経由として同じ gate を通す
- CLI 呼び出しがどの terminal から来たか(`caller`、agent.* の `parent`・fan-out 承認・`agent.report` の報告元)は、client の申告(`CLAIR_TERMINAL_KEY`)ではなく、GUI が socket の peer pid(`LOCAL_PEERPID`)からプロセスの祖先をたどり、Clair の terminal pane の shell pid に当たったものとして決める。当たらなければ caller なし。Clair の外からの CLI 呼び出しも同じ gate を通り、AI 不可の command は承認カードを出す(`clair open` だけは承認なし。AI 可で write 未満の command は呼び出し元によらず承認なし)。限界: double-fork で shell の祖先から外れたプロセスは Clair の外として扱う(gate は同じなので承認は迂回できない)。同じ uid のプロセスは `~/.clair` やプロンプトのファイル、daemon の socket(pane への入力)に直接触れられ、根本対策は子 agent の sandbox 化(#75)と concierge プロンプトの承認制(#76)
- command risk は固定 metadata と runtime preflight で判定し、必要な承認を GUI に
  表示する。AI の自己申告 risk を authorization に使わない
- 設定「連携」の「エージェントの操作を承認なしで許可」で、オーナーは固定リスト(`agent.launch` / `agent.send` / `pane.close` / `pane.move` / `pane.swap` / `tab.close` / `diff.close` / `notice.markRead` / `todo.update` / `file.preview` / `tool.add` / `tool.open`)の承認カードを command ごとに外せる。同じカードの「Claude Code の確認なしで Clair のツールを使う」は `~/.claude/settings.json` の `permissions.allow` に plugin の MCP server の `mcp__plugin_clair_clair` を足し外しし(以前の `mcp__clair` は外す)、Claude Code 自身の確認を省く(write 以上は上の gate が残る)。既定は承認あり。ただし `todo.update` は既定で承認なし(ADR-0027 追記、設定で戻せる)。外すのは caller が Clair の terminal で、runtime risk がその command の固定 risk 以下のときだけ(未保存の `tab.close` などはカードを出す)。設定は AI 不可の `settings.set` でだけ変わる([ADR-0027](decisions/0027-agent-auto-approve.md))
- Clair の terminal で起動した agent の bell / 通知要求 / 終了を記録し、Clair が前面にないとき macOS notification を送る。通知要求の title / body と、terminal が報告する session title は Mac 上の通知と履歴に表示する。通常の terminal は通知しない。Mate の依頼が走る pane(`todo.run` がカードを結んだ pane)の macOS notification は Mate からのメッセージとして出す: 題は Mate の名前、副題は「Project · 依頼の題」、本文は通知の本文(無ければ「完了」などの事実)、画像に Mate の顔(入力待ちは問い、完了は笑み、失敗は ×)を添える(2026-12-16 オーナー依頼)
- 通知一覧は右端からスライドする通知パネルに置く(⇧⌘H か status bar 右端の通知ボタンで開閉、Esc でも閉じる。2026-11-05 オーナー依頼で popover から移した)。行から対象 terminal へ移動し既読にする。記録は session 状態と Project badge にも使う
- Clair が前面のあいだに記録した通知は右下(承認カード・更新トーストの上)にカードとして積む(新しいものが下、最大 4 枚、残りは「ほか N 件」)。カードは右から入り、10 秒たつか、×・右へのドラッグ・カードのクリック・対象 pane の focus で右へ消える。時間切れ・×・ドラッグで消えても既読にはならず、パネルと badge には未読で残る(2026-11-11 オーナー依頼)。Mate の依頼の完了は Mate の一覧で分かるので、カードも未読の数も出さず、既読で履歴にだけ残す(質問・失敗・報告なしの停止は出す。2026-12-24 オーナー依頼)。背面のときは macOS notification を使う。カードとパネルの行は terminal のタイトル、Project・agent・terminal・事実、agent の言葉(OSC の本文か、下記の完了時の返答)の先頭数行を出す
- Clair のハーネス([ADR-0042](decisions/0042-clair-harness.md)): 同じ hooks が、Clair の terminal の中の Claude Code に、起動・resume・/clear・compaction のたびに `clair harness`(GUI 不要。同梱の決まりと `~/.clair/rules/*.md` を名前順に出す)を文脈として渡し、`AskUserQuestion` を拒否して判断シートで聞かせる(出す前に、事情を知らない新しい subagent に下書きを読ませて通じるか確かめさせる。[ADR-0041](decisions/0041-one-question-at-a-time.md) 2027-01-01 追記)。ハーネスの中の「Clair の操作」(よく使う command の早見表)は MCP server が `initialize` の `instructions` としても返し、Clair の terminal の外の agent にも届く。カードの無い agent は `todo.attach title`(AI 可、承認なし、Clair の terminal からだけ)で呼んだ pane にカードを作って付け(付いていればそれを返す)、そのカードの agent として `ask.post` / `ask.reply` / `todo.update` を使う。付け先は workspace に保存して再起動後も残し、pane を閉じると外す。チャットのペインの `claude` は `CLAIR_TERMINAL_KEY=chat:<session>` で起動し(Clair は呼び出し元をこのプロセスの pid で判定する)、`clair harness` はチャット用の決まり(判断シートで聞く・道具と記録。自律して最後まで進める決まりと完了報告は無い)を出す。チャットも `todo.attach` / `ask.post` / `ask.reply` を使え、判断シートの1行はチャットのメッセージとして届く(ターンの途中なら終わってから)
- Claude Code の plugin([ADR-0043](decisions/0043-claude-code-plugin.md)): Clair は MCP server(`clair mcp serve`)・同梱の skill(`clair-agents` / `clair-preview` / `clair-todo` / `clair-card` / `clair-sweep`)・hooks(状態の報告とハーネス)を1つの plugin `clair@clair` にまとめ、`~/Library/Application Support/Clair/claude-plugin` の directory marketplace に書く。設定の「連携」と palette(`claudePlugin.install` / `claudePlugin.uninstall`、AI 不可)が `claude plugin marketplace add` と `claude plugin install` で入れ・外し、入れるときは以前に1つずつ入れたもの(`~/.claude/settings.json` の Clair の hooks、`~/.claude/skills` の Clair の skill、user scope の `clair` MCP server、`mcp__clair` の許可)を外す(出荷どおりの skill は消し、違えば `SKILL.md.bak` にする)。Claude Code は directory の plugin をその場から読むので、Clair は起動のたびに plugin を書き直し、次の session から新しい版が届く(入れ直しは要らない)。Codex など他の agent 向けの skill は「Agent skill をインストール」で `~/.agents/skills` に置く
- Claude Code の hooks が `agent.report state=done` に添える最後の返答(Stop の `last_assistant_message`)は、GUI が「完了」通知の本文として記録する。報告できるのは Clair の terminal だけで、OSC の本文と同じく terminal から来たテキストとして扱う。未読の「完了」がある pane と、依頼が完了した Mate の pane の入力待ちベルは重ねて記録せず、その pane が working に戻ると「完了」は既読になる
- Project / terminal 単位で notification を mute できる
- agent は `notice.post title= [body=] [project=] [open=]` で通知を出せる(#71)。mute と履歴は terminal の通知と同じに従い、全体で 1 分 5 件まで(超えると preconditionFailed)。クリックで `open` の Project 内ファイルかチャット履歴 id を開く
- agent は `history.list [since until project provider query limit]`(read、AI 可、応答は JSON)でチャット履歴を一覧できる(#68)。since / until はローカル日付の YYYY-MM-DD(until を含む、既定は今日)で最終活動日時で絞り、project はそのフォルダ以下、provider は `claude` / `codex` / `opencode`、query は履歴画面の検索と同じ判定、limit の既定は 50。各要素は `id`(`history.open` 用の `<Provider>:<sessionID>`、例 `Claude Code:<uuid>`)・`sessionID`(`agent.launch resume=` 用の provider-native id)・provider・title・project・start / last・promptCount・resumeCommand で、本文は返さない

## 10. Mobile

製品クライアントは PWA ではなく署名済みの iOS/iPadOS ネイティブアプリとする
([ADR-0015](decisions/0015-native-mobile-apns.md))。Web UI は開発用の検証・診断に
限定する。

mobile は薄い操作クライアントとして次を行う。

- workspace、tab、split、worktree の閲覧
- ファイルの段階的な読み込み
- terminal の attach と入力(Mac と mobile の入力は broker 到着順で同じ PTY へ)
- agent session の開始、停止、承認
- review thread の閲覧、コメント、提案の apply/reject
- pairing、device scope、revoke の管理
- 承認要求、review 完了、session 異常を APNs 通知で受け取る
- 通知タップから対象 workspace / review thread / terminal session へ deep link
- foreground / background / terminated のどの状態でも、再接続時に revision を検証

通信プロトコルには revision、request ID、capability、idempotency を含め、古い
クライアントからの更新で新しい編集を壊さない。通知 payload に機密のコード内容を
含めず、opaque な resource ID とイベント種別だけを持つ。詳細は認証済み接続で
取得する。APNs 認証情報を Mac アプリへ埋め込まない。relay は配送だけを担当し、
コード内容、agent の秘密、プロジェクト全体を保持しない。

mobile に terminal output や diff を永続 cache しない。mobile は source editor や
merge editor を持たない(2026-09-23 オーナー決定)。

## 11. Runtime identity と更新

- Clair Stable と Clair Dev を別 bundle ID、別 settings 領域で並行起動する
  ([ADR-0008](decisions/0008-stable-dev-runtime-identity.md))
- Dev は checkout ごとに 1 instance。main checkout は `Clair Dev`、git worktree は
  `Clair Dev (<folder>)` の data 領域・socket・daemon を持ち、並べて `make dev` できる
  (`CLAIR_DATA_DIR`、`scripts/dev-env.sh`)。bundle ID と settings は Dev で共有する
- Clair RC は main の HEAD を `rc` prerelease として配布する第 3 の channel。別 bundle ID・
  別 data 領域・RC アイコンを持ち、`rc` feed からだけ更新する。clair-task の完了時にオーナーが選んだときだけ
  RC workflow を起動する([ADR-0023](decisions/0023-rc-channel.md))
- Stable artifact はオーナーの Mac で `scripts/release.sh` が build・署名し
  (macOS runner が確保できないことが多いため。2026-12-25 オーナー決定)、`Diwamoto/clair` の GitHub Release へ発行する
  ([ADR-0009](decisions/0009-stable-github-update-distribution.md)、
  [release runbook](runbooks/release.md))。Apple Developer ID signing と notarization は
  一般配布が必要になるまで後続判断
- app 内で update を表示し、click で download・reattach・restart する。download は
  3 回まで試行する
- terminal の切断・stall、update の失敗、Clair の crash は `[auto]` issue として
  `Diwamoto/clair` に報告する。投稿は利用者自身の `gh` ログインで、push 権限がある
  場合だけ行う([ADR-0021](decisions/0021-anomaly-reports-to-github-issues.md))
- AppKit がイベント処理中に握りつぶした例外(crash report が出ず、window だけ消える)は
  data directory の `exceptions.log` に残す。command「前回のクラッシュを調査」
  (`app.investigateCrash`)は、その例外・最新の crash report・異常報告の履歴・直近 2 時間の
  system log の error を `crash-investigation.md` にまとめ、既定の Agent に調査させる
- Stable から Clair source を開き、terminal/agent で Dev を build・起動して変更を
  確認できる

## 12. 完成の定義

- editor 経路に WebView がない
- 10 MiB 級ファイルで全行 eager layout を行わない
- 日本語 IME と Unicode を含む編集が正しい
- マルチカーソル、検索/置換、Undo/Redo が一貫している
- syntax highlight と LSP 由来の diagnostic が実ファイルで動作する
- AI review の anchor が revision-aware で、提案を安全に適用できる
- terminal は libghostty を使い、PTY/session と描画が分離している
- Mac と mobile が secure pairing と明示的な権限で**同じ session** を操作できる
- mobile は署名済みの iOS/iPadOS ネイティブアプリである
- APNs 通知から workspace / review / agent の対象画面へ遷移できる
- CodeMirror、CodeEdit、libvterm、Rust bridge に戻る runtime fallback がない
- module / 型 / ファイル名に `v2` が残っていない
- 性能・メモリ・IME・レビュー適用の回帰テストがある
- 日常操作の体感が ccedit より明確に快適である

## 13. 後続ロードマップ

cutover 条件には含めないが、この順で追う。

1. **Go editor support**: generic LSP 基盤を gopls で第一級にする。補完、診断、
   定義ジャンプ、参照検索、rename、code action、format、symbol 検索。Swift/Rust を
   第一級にすることは約束に含めない。(2026-10-03: hover、引数のヒント、rename、code action、format、
   ファイル内シンボル、問題の一覧を generic LSP で全言語に実装。§5.11)
2. **Debugger**: DAP を共通基盤とし、Go/Delve を最初の第一級 debugger にする。
3. **Mobile branch review**: branch 全体の diff review、merge 承認、対応 agent の
   structured prompt/interrupt。
4. **Dev Container**: 既存 `.devcontainer/devcontainer.json` を検出・起動する。
   devcontainer 作成 UI や独自環境定義は対象外。
5. **First-party additions**: API tester 等。third-party plugin runtime や互換性
   contract は作らない。

## 14. 対象外

- Windows/Linux frontend
- VS Code extension、`tasks.json` の互換実行
- third-party plugin SDK、marketplace
- team workspace、共同編集、role、organization audit
- Clair account、設定同期、hosted agent、cloud/VM provisioning
- mobile full IDE、mobile source editor、汎用 remote shell の新規起動
- Clair 独自 task runner。build/test/run/lint は terminal か agent が実行する
- agent TUI の screen scraping による semantic status/approval 推測
- terminal transcript の session 終了後保存
