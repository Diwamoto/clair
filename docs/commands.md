# Clair コマンド一覧

<!-- Generated from CommandRegistry.workbench (packages/ClairWorkspace/CommandReference.swift). Do not edit by hand:
     CLAIR_UPDATE_DOCS=1 swift test --filter CommandReferenceTests -->

Clair の操作はすべて Command Registry (ADR-0007) のコマンドです。同じコマンドを次の入口から実行できます。

- **⌘K コマンドパレット**: 英語名・日本語名・サブコマンド (下表のコマンド列) のどれでも検索できます。UI 言語が日本語でも英語のサブコマンドで引けます。
- **CLI**: `clair <コマンド列> [key=value …]` (サブコマンドは snake_case だけ。camelCase や点区切りの ID は通りません) (例: `clair pane split_right`, `clair tab open path=README.md`)。
- **MCP**: AI 列が ✓ のコマンドは MCP ツールとして agent に公開されます (名前は ID の `.` を `_` にしたもの: `pane.splitRight` → `mcp__clair__pane_splitRight`)。

列の意味: **⌘K** はパレットに出るか (必須引数があるものは出ません)、**リスク** は read < additive < write < destructive < external
(destructive 以上は実行前に確認)、**引数** の `?` は省略可。

## pane

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `pane split_right` | `pane.splitRight` | Pane: Split Right | ペインを右に分割 | ⌘D | additive | ✓ | ✓ |  |
| `pane split_down` | `pane.splitDown` | Pane: Split Down | ペインを下に分割 | ⌘⇧D | additive | ✓ | ✓ |  |
| `pane split_stacked` | `pane.splitStacked` | Pane: Split Stacked | ペインを重ねて開く | ⌃⌘D | additive | ✓ | ✓ |  |
| `pane focus_next` | `pane.focusNext` | Pane: Focus Next | ペインのフォーカスを右へ |  | read | ✓ | ✓ |  |
| `pane focus_previous` | `pane.focusPrevious` | Pane: Focus Previous | ペインのフォーカスを左へ |  | read | ✓ | ✓ |  |
| `pane focus` | `pane.focus` | Pane: Focus | ペインにフォーカス |  | read | ✓ |  | `id`: int |
| `pane maximize` | `pane.maximize` | Pane: Maximize | ペインを最大化 | ⌃⌘M | read | ✓ | ✓ |  |
| `pane equalize` | `pane.equalize` | Pane: Equalize | 分割を均等化 | ⌃⌘= | read | ✓ | ✓ |  |
| `pane set_ratio` | `pane.setRatio` | Pane: Set Ratio | 分割比を変更 |  | read | ✓ |  | `id`: int<br>`ratio`: double |
| `pane move` | `pane.move` | Pane: Move | ペインを移動 |  | write | ✓ |  | `id`: int<br>`target`: int<br>`edge`: string |
| `pane stack` | `pane.stack` | Pane: Stack | ペインを重ねる | ⌃⌘S | write | ✓ | ✓ | `id?`: int<br>`target?`: int |
| `pane stack_next` | `pane.stackNext` | Pane: Stack Next | 重なりの次のペイン | ⌥⌘→ | read | ✓ | ✓ |  |
| `pane stack_previous` | `pane.stackPrevious` | Pane: Stack Previous | 重なりの前のペイン | ⌥⌘← | read | ✓ | ✓ |  |
| `pane swap` | `pane.swap` | Pane: Swap | ペインの表示を入れ替え |  | write | ✓ |  | `idA`: int<br>`idB`: int |
| `pane close` | `pane.close` | Pane: Close | ペインを閉じる | ⌘W | write | ✓ | ✓ |  |
| `pane open` | `pane.open` | Pane: Open | ペインを開く |  | additive | ✓ |  | `kind`: string (editor / terminal) |

## tab

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `tab split` | `tab.split` | Tab: Split | タブを分割して開く |  | additive | ✓ |  | `path`: string<br>`target`: int<br>`edge`: string |
| `tab open` | `tab.open` | Tab: Open | ファイルを開く |  | read | ✓ |  | `path`: string |
| `tab activate` | `tab.activate` | Tab: Activate | タブを切り替え |  | read | ✓ |  | `path`: string |
| `tab next` | `tab.next` | Tab: Next | 次のタブ | ⌃⌘→ | read | ✓ | ✓ |  |
| `tab previous` | `tab.previous` | Tab: Previous | 前のタブ | ⌃⌘← | read | ✓ | ✓ |  |
| `tab reopen_closed` | `tab.reopenClosed` | Tab: Reopen Closed | 閉じたタブを再度開く | ⌘⇧T | additive | ✓ | ✓ |  |
| `tab reorder` | `tab.reorder` | Tab: Reorder | タブを並べ替え |  | read | ✓ |  | `source`: string<br>`target`: string |
| `tab move` | `tab.move` | Tab: Move | タブを移動 |  | read | ✓ |  | `path`: string<br>`target`: string |
| `tab close` | `tab.close` | Tab: Close | タブを閉じる |  | write | ✓ | ✓ | `path?`: string |

## terminal

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `terminal show` | `terminal.show` | Terminal: Show | ターミナルを開く | ⌘J | additive | ✓ | ✓ |  |
| `terminal list` | `terminal.list` | Terminal: List | ターミナル一覧 |  | read | ✓ |  |  |
| `terminal new` | `terminal.new` | Terminal: New | 新しいターミナルを開く |  | additive |  | ✓ |  |
| `terminal ask_agent` | `terminal.askAgent` | Terminal: Ask Agent | ターミナルの選択範囲を Agent に聞く |  | read |  | ✓ |  |

## agent

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `agent launch` | `agent.launch` | Agent: Launch | エージェントを起動 |  | external | ✓ |  | `profile`: string (7 種)<br>`prompt?`: string<br>`branch?`: string<br>`direction?`: string (right / down)<br>`parent?`: string<br>`resume?`: string<br>`review?`: bool<br>`opening?`: string<br>`project?`: string<br>`sandbox?`: bool<br>`model?`: string<br>`effort?`: string (low / medium / high / xhigh / max) |
| `agent chat` | `agent.chat` | Agent: Chat | Clair Agent を開く | ⌃⌘N | external |  |  | `resume?`: string<br>`fork?`: string |
| `agent status` | `agent.status` | Agent: Status | エージェントの状態 |  | read | ✓ |  | `key`: string |
| `agent output` | `agent.output` | Agent: Output | エージェントの出力 |  | read | ✓ |  | `key`: string<br>`lines?`: int |
| `agent send` | `agent.send` | Agent: Send | エージェントに入力を送る |  | write | ✓ |  | `key`: string<br>`text`: string |
| `agent close` | `agent.close` | Agent: Close | エージェントのペインを閉じる |  | read | ✓ |  | `key`: string<br>`parent?`: string |
| `agent sandboxes prune` | `agent.sandboxes.prune` | Agent: Sandboxes Prune | 残った sandbox を片付ける |  | read | ✓ |  |  |
| `agent list` | `agent.list` | Agent: List | エージェント一覧 |  | read | ✓ |  |  |
| `agent history` | `agent.history` | Agent: History | エージェントペインの記録 |  | read | ✓ |  | `since?`: string<br>`until?`: string<br>`project?`: string |
| `agent report` | `agent.report` | Agent: Report | エージェントの状態を報告 |  | read | ✓ |  | `state`: string (working / blocked / done)<br>`session?`: string<br>`parent?`: string<br>`message?`: string |
| `agent mention` | `agent.mention` | Agent: Mention | 選択範囲を Claude Code に送る | ⌥⌘K | read |  | ✓ |  |
| `agent ask` | `agent.ask` | Agent: Ask | 選択範囲を Agent に送る |  | read |  | ✓ |  |
| `agent edit_agents_md` | `agent.editAgentsMd` | Agent: Edit Agents Md | Edit AGENTS.md |  | additive |  | ✓ |  |
| `agent edit_claude_md` | `agent.editClaudeMd` | Agent: Edit Claude Md | Edit CLAUDE.md |  | additive |  | ✓ |  |
| `agent edit_user_claude_md` | `agent.editUserClaudeMd` | Agent: Edit User Claude Md | Edit User CLAUDE.md |  | additive |  | ✓ |  |

## history

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `history open` | `history.open` | History: Open | チャット履歴をタブで開く |  | read | ✓ |  | `id`: string |
| `history list` | `history.list` | History: List | チャット履歴を一覧 |  | read | ✓ |  | `since?`: string<br>`until?`: string<br>`project?`: string<br>`provider?`: string (claude / codex / opencode)<br>`query?`: string<br>`limit?`: int |
| `history show_panel` | `history.showPanel` | History: Show Panel | Mate の一覧を表示 |  | read |  | ✓ |  |

## todo

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `todo list` | `todo.list` | Todo: List | TODO 一覧 |  | read | ✓ |  | `done?`: bool |
| `todo add` | `todo.add` | Todo: Add | TODO を追加 |  | additive | ✓ |  | `title`: string<br>`priority?`: int<br>`due?`: string<br>`body?`: string<br>`project?`: string |
| `todo attach` | `todo.attach` | Todo: Attach | カードを付ける |  | additive | ✓ |  | `title`: string<br>`parent?`: string |
| `todo update` | `todo.update` | Todo: Update | TODO を更新 |  | write | ✓ |  | `path`: string<br>`title?`: string<br>`priority?`: int<br>`due?`: string<br>`done?`: bool<br>`appendBody?`: string<br>`branch?`: string<br>`pr?`: string<br>`agent?`: string<br>`project?`: string<br>`result?`: string<br>`note?`: string<br>`checked?`: string<br>`output?`: string<br>`pending?`: string<br>`worktree?`: string<br>`archived?`: bool<br>`later?`: bool |
| `todo run` | `todo.run` | Todo: Run | カードの agent を起動 |  | write |  |  | `path`: string<br>`message?`: string<br>`model?`: string<br>`effort?`: string |

## mate

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `mate open` | `mate.open` | Mate: Open | Mate の依頼をペインで開く |  | read |  |  | `path`: string<br>`beside?`: bool |
| `mate preview` | `mate.preview` | Mate: Preview | Mate のファイルをプレビュー |  | read |  |  | `path`: string |
| `mate thread` | `mate.thread` | Mate: Thread | Mate の依頼の会話を読む |  | read | ✓ |  | `path`: string |
| `mate ask` | `mate.ask` | Mate: Ask | Mate に頼む | ⌘⇧I | read |  | ✓ |  |

## schedule

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `schedule list` | `schedule.list` | Schedule: List | スケジュール一覧 |  | read | ✓ |  |  |
| `schedule add` | `schedule.add` | Schedule: Add | スケジュールを追加 |  | additive |  |  | `time`: string<br>`days?`: string<br>`project`: string<br>`prompt`: string<br>`profile?`: string (7 種)<br>`key?`: string<br>`catchUp?`: bool |
| `schedule remove` | `schedule.remove` | Schedule: Remove | スケジュールを削除 |  | write |  |  | `id`: string |

## diff

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `diff open` | `diff.open` | Diff: Open | 差分を開く |  | read | ✓ |  | `path`: string<br>`staged`: bool<br>`untracked`: bool<br>`against?`: string<br>`proposal?`: string |
| `diff activate` | `diff.activate` | Diff: Activate | 差分タブを切り替え |  | read | ✓ |  | `path`: string<br>`staged`: bool<br>`untracked`: bool<br>`against?`: string<br>`proposal?`: string |
| `diff close` | `diff.close` | Diff: Close | 差分タブを閉じる |  | write | ✓ |  | `path`: string<br>`staged`: bool<br>`untracked`: bool<br>`against?`: string<br>`proposal?`: string |

## file

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `file save` | `file.save` | File: Save | 保存 | ⌘S | write | ✓ | ✓ |  |
| `file new` | `file.new` | File: New | 新しいファイル | ⌘N | read |  | ✓ |  |
| `file open` | `file.open` | File: Open | パスからファイルを開く |  | additive | ✓ |  | `path`: string<br>`line?`: int<br>`column?`: int<br>`wait?`: bool |
| `file is_open` | `file.isOpen` | File: Is Open | ファイルがタブで開いているか |  | read | ✓ |  | `path`: string |
| `file preview` | `file.preview` | File: Preview | HTML をプレビュー |  | write | ✓ |  | `path`: string<br>`project?`: string<br>`parent?`: string |

## project

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `project list` | `project.list` | Project: List | プロジェクト一覧 |  | read | ✓ |  |  |
| `project switch` | `project.switch` | Project: Switch | プロジェクトを切り替え |  | read | ✓ |  | `name`: string |
| `project close` | `project.close` | Project: Close | プロジェクトを閉じる |  | write |  |  | `name`: string |
| `project rename` | `project.rename` | Project: Rename | プロジェクト名を変更 |  | write |  |  | `name`: string<br>`label`: string |
| `project set_color` | `project.setColor` | Project: Set Color | タブグループの色を変更 |  | write |  |  | `name`: string<br>`color`: string |
| `project add_folder` | `project.addFolder` | Project: Add Folder | プロジェクトにフォルダを追加 |  | additive |  |  | `name`: string<br>`path`: string |
| `project remove_folder` | `project.removeFolder` | Project: Remove Folder | プロジェクトからフォルダを外す |  | write |  |  | `name`: string<br>`path`: string |
| `project move` | `project.move` | Project: Move | タブグループを移動 |  | write |  |  | `name`: string<br>`offset`: int |
| `project open` | `project.open` | Project: Open | フォルダをプロジェクトとして開く |  | additive |  |  | `path`: string |
| `project choose` | `project.choose` | Project: Choose | フォルダを選んでプロジェクトを開く | ⌘⇧N | read |  | ✓ |  |

## tool

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `tool list` | `tool.list` | Tool: List | HTML ツール一覧 |  | read | ✓ |  |  |
| `tool add` | `tool.add` | Tool: Add | HTML ツールを追加 |  | write | ✓ |  | `path`: string<br>`open?`: bool<br>`project?`: string<br>`parent?`: string |
| `tool gallery` | `tool.gallery` | Tool: Gallery | HTML ツールの一覧を開く |  | read |  | ✓ |  |
| `tool open` | `tool.open` | Tool: Open | HTML ツールを開く |  | write | ✓ |  | `name`: string<br>`project?`: string<br>`parent?`: string |
| `tool show_panel` | `tool.showPanel` | Tool: Show Panel | HTML ツールを表示 |  | read |  | ✓ |  |

## finder

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `finder open` | `finder.open` | Finder: Open | ファイルブラウザを開く | ⌥⌘B | read |  | ✓ | `path?`: string |
| `finder reveal` | `finder.reveal` | Finder: Reveal | ファイルブラウザで表示 |  | additive | ✓ |  | `path`: string |
| `finder selection` | `finder.selection` | Finder: Selection | ファイルブラウザの選択を取得 |  | read | ✓ |  |  |
| `finder propose` | `finder.propose` | Finder: Propose | ファイル操作を提案 |  | additive | ✓ |  | `folder`: string<br>`ops`: string |
| `finder proposal` | `finder.proposal` | Finder: Proposal | 提案の結果を取得 |  | read | ✓ |  | `id`: string |
| `finder apply_proposal` | `finder.applyProposal` | Finder: Apply Proposal | 提案を適用 |  | write |  |  | `id`: string<br>`picked`: string |
| `finder reject_proposal` | `finder.rejectProposal` | Finder: Reject Proposal | 提案を却下 |  | write |  |  | `id`: string |
| `finder add_favorite` | `finder.addFavorite` | Finder: Add Favorite | よく使う項目に追加 |  | write |  |  | `path`: string |
| `finder remove_favorite` | `finder.removeFavorite` | Finder: Remove Favorite | よく使う項目から外す |  | write |  |  | `path`: string |

## ask

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `ask post` | `ask.post` | Ask: Post | 判断シートで質問 |  | additive | ✓ |  | `card`: string<br>`questions`: string<br>`parent?`: string |
| `ask reply` | `ask.reply` | Ask: Reply | 判断シートの相談に返事 |  | additive | ✓ |  | `card`: string<br>`question`: string<br>`text`: string<br>`revised?`: string<br>`parent?`: string |
| `ask consult` | `ask.consult` | Ask: Consult | 判断シートで相談 |  | write |  |  | `card`: string<br>`question`: string<br>`text`: string |
| `ask return` | `ask.return` | Ask: Return | 判断シートの問を突き返す |  | write |  |  | `card`: string<br>`question`: string<br>`reason?`: string<br>`delegate?`: bool |
| `ask dismiss` | `ask.dismiss` | Ask: Dismiss | 判断シートを見送る |  | write |  |  | `card`: string |
| `ask answer` | `ask.answer` | Ask: Answer | 判断シートに回答 |  | write |  |  | `card`: string<br>`answers`: string<br>`comment?`: string<br>`notes?`: string |

## editor

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `editor context` | `editor.context` | Editor: Context | 現在のファイルと選択範囲を取得 |  | read | ✓ |  |  |
| `editor navigate_back` | `editor.navigateBack` | Editor: Navigate Back | 前の位置に戻る | ⌃- | read |  | ✓ |  |
| `editor navigate_forward` | `editor.navigateForward` | Editor: Navigate Forward | 次の位置に進む | ⌃⇧- | read |  | ✓ |  |
| `editor zoom_in` | `editor.zoomIn` | Editor: Zoom In | 文字を大きく | ⌘= | read |  | ✓ |  |
| `editor zoom_in_alt` | `editor.zoomInAlt` | Editor: Zoom In Alt | 文字を大きく | ⌘+ | read |  |  |  |
| `editor zoom_out` | `editor.zoomOut` | Editor: Zoom Out | 文字を小さく | ⌘- | read |  | ✓ |  |
| `editor zoom_reset` | `editor.zoomReset` | Editor: Zoom Reset | 文字サイズを元に戻す | ⌘0 | read |  | ✓ |  |
| `editor replace` | `editor.replace` | Editor: Replace | 置換 | ⌥⌘F | read |  | ✓ |  |
| `editor toggle_wrap` | `editor.toggleWrap` | Editor: Toggle Wrap | 行の折り返しを切り替え | ⌥Z | write |  | ✓ |  |
| `editor fold` | `editor.fold` | Editor: Fold | 折りたたむ | ⌥⌘[ | read |  | ✓ |  |
| `editor unfold` | `editor.unfold` | Editor: Unfold | 展開する | ⌥⌘] | read |  | ✓ |  |
| `editor fold_all` | `editor.foldAll` | Editor: Fold All | すべて折りたたむ | ⌃⌥[ | read |  | ✓ |  |
| `editor unfold_all` | `editor.unfoldAll` | Editor: Unfold All | すべて展開する | ⌃⌥] | read |  | ✓ |  |
| `editor definition` | `editor.definition` | Editor: Definition | 定義へ移動 | ⌃⌘J | read |  | ✓ |  |
| `editor markdown_preview` | `editor.markdownPreview` | Editor: Markdown Preview | プレビュー / 表で開く | ⌘⇧V | additive |  | ✓ |  |
| `editor references` | `editor.references` | Editor: References | 参照を検索 | ⌃⌘R | read |  | ✓ |  |
| `editor format` | `editor.format` | Editor: Format | ドキュメントを整形 | ⌃⌥F | write |  | ✓ |  |
| `editor language` | `editor.language` | Editor: Language | ファイルの言語を指定 |  | write |  |  | `language`: string |
| `editor hover` | `editor.hover` | Editor: Hover | ホバー情報を表示 |  | read |  | ✓ |  |
| `editor rename` | `editor.rename` | Editor: Rename | シンボルの名前を変更 |  | read |  | ✓ |  |
| `editor code_action` | `editor.codeAction` | Editor: Code Action | クイックフィックス… | ⌘. | read |  | ✓ |  |
| `editor file_symbols` | `editor.fileSymbols` | Editor: File Symbols | ファイル内のシンボルへ移動 | ⌘⇧O | read |  | ✓ |  |
| `editor problems` | `editor.problems` | Editor: Problems | 問題の一覧 | ⌘⇧M | read |  | ✓ |  |
| `editor diagnostics` | `editor.diagnostics` | Editor: Diagnostics | 診断（エラー・警告）を取得 |  | read | ✓ |  | `path?`: string |

## explorer

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `explorer toggle` | `explorer.toggle` | Explorer: Toggle | フォルダを開閉 |  | read | ✓ |  | `path`: string |
| `explorer show` | `explorer.show` | Explorer: Show | エクスプローラーを表示 |  | read |  | ✓ |  |

## settings

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `settings open` | `settings.open` | Settings: Open | 設定を開く | ⌘, | read | ✓ | ✓ | `section?`: string (9 種) |
| `settings close` | `settings.close` | Settings: Close | 設定を閉じる |  | read | ✓ | ✓ |  |
| `settings set` | `settings.set` | Settings: Set | 設定を変更 |  | write |  |  | `key`: string (37 種)<br>`value`: bool |
| `settings choose` | `settings.choose` | Settings: Choose | 設定の選択肢を変更 |  | write |  |  | `key`: string (15 種)<br>`value`: string |
| `settings font` | `settings.font` | Settings: Font | フォントを変更 |  | write |  |  | `key`: string (editor / terminal)<br>`value`: string |
| `settings file_associations` | `settings.fileAssociations` | Settings: File Associations | 拡張子の言語を設定 |  | write |  |  | `value`: string |
| `settings language_server` | `settings.languageServer` | Settings: Language Server | 言語サーバーを設定 |  | write |  |  | `language`: string<br>`value`: string |

## cli

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `cli install` | `cli.install` | Cli: Install | clair コマンドをインストール |  | write |  | ✓ |  |
| `cli uninstall` | `cli.uninstall` | Cli: Uninstall | clair コマンドをアンインストール |  | write |  | ✓ |  |

## skill

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `skill install` | `skill.install` | Skill: Install | Agent skill をインストール(Codex など) |  | write |  | ✓ |  |
| `skill uninstall` | `skill.uninstall` | Skill: Uninstall | Agent skill をアンインストール(Codex など) |  | write |  | ✓ |  |

## claudeEditor

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `claude_editor install` | `claudeEditor.install` | Claude Editor: Install | Claude Code の Ctrl+G で Clair を使う |  | write |  | ✓ |  |
| `claude_editor uninstall` | `claudeEditor.uninstall` | Claude Editor: Uninstall | Claude Code の Ctrl+G で Clair を使わない |  | write |  | ✓ |  |

## claudePlugin

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `claude_plugin install` | `claudePlugin.install` | Claude Plugin: Install | Claude Code に Clair の plugin を入れる |  | write |  | ✓ |  |
| `claude_plugin uninstall` | `claudePlugin.uninstall` | Claude Plugin: Uninstall | Claude Code から Clair の plugin を外す |  | write |  | ✓ |  |

## sidebar

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `sidebar toggle` | `sidebar.toggle` | Sidebar: Toggle | サイドバーの表示切替 | ⌘B | read |  | ✓ |  |

## window

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `window restart` | `window.restart` | Window: Restart | ウインドウを再起動 | ⌘R | write |  | ✓ |  |

## app

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `app restart` | `app.restart` | App: Restart | アプリを再起動 |  | external |  | ✓ |  |
| `app investigate_crash` | `app.investigateCrash` | App: Investigate Crash | 前回のクラッシュを調査 |  | external |  | ✓ |  |

## palette

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `palette commands` | `palette.commands` | Palette: Commands | コマンドパレット | ⌘K | read |  |  |  |
| `palette commands_alt` | `palette.commandsAlt` | Palette: Commands Alt | コマンドパレット | ⌘⇧P | read |  |  |  |
| `palette files` | `palette.files` | Palette: Files | ファイルへ移動 | ⌘P | read |  |  |  |
| `palette search` | `palette.search` | Palette: Search | Project を検索 | ⌘⇧F | read |  |  |  |
| `palette find` | `palette.find` | Palette: Find | 検索 | ⌘F | read |  |  |  |
| `palette compare` | `palette.compare` | Palette: Compare | Compare With…（アクティブファイルと比較） |  | read |  | ✓ |  |
| `palette recent` | `palette.recent` | Palette: Recent | Open Recent…（最近開いたファイル） |  | read |  | ✓ |  |
| `palette close` | `palette.close` | Palette: Close | パレットを閉じる |  | read |  |  |  |
| `palette symbols` | `palette.symbols` | Palette: Symbols | シンボルへ移動 | ⌘T | read |  |  |  |
| `palette references` | `palette.references` | Palette: References | 参照一覧 |  | read |  |  |  |
| `palette languages` | `palette.languages` | Palette: Languages | 言語モードを変更 |  | read |  | ✓ |  |

## notice

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `notice mark_read` | `notice.markRead` | Notice: Mark Read | 通知を既読にする |  | write | ✓ | ✓ | `project?`: string |
| `notice post` | `notice.post` | Notice: Post | 通知を出す |  | additive | ✓ |  | `title`: string<br>`body?`: string<br>`project?`: string<br>`open?`: string<br>`parent?`: string |
| `notice clear` | `notice.clear` | Notice: Clear | 通知履歴を消去 |  | write |  | ✓ |  |
| `notice toggle` | `notice.toggle` | Notice: Toggle | 通知一覧 | ⌘⇧H | read |  | ✓ |  |
| `notice mute_project` | `notice.muteProject` | Notice: Mute Project | Project の通知をミュート |  | write |  |  | `name`: string<br>`muted`: bool |
| `notice mute_pane` | `notice.mutePane` | Notice: Mute Pane | ターミナルの通知をミュート |  | write |  |  | `id`: int<br>`muted`: bool |

## debug

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `debug open` | `debug.open` | Debug: Open | 実行とデバッグ |  | read |  | ✓ |  |
| `debug launch` | `debug.launch` | Debug: Launch | Go をデバッグ起動 |  | external |  |  | `program`: string<br>`mode?`: string (debug / test / exec) |
| `debug attach` | `debug.attach` | Debug: Attach | Go プロセスに接続 |  | external |  |  | `pid`: int |
| `debug breakpoint` | `debug.breakpoint` | Debug: Breakpoint | ブレークポイントを切り替え |  | write |  |  | `path`: string<br>`line`: int |
| `debug select_thread` | `debug.selectThread` | Debug: Select Thread | デバッグスレッドを選択 |  | read |  |  | `id`: int |
| `debug select_frame` | `debug.selectFrame` | Debug: Select Frame | スタックフレームを選択 |  | read |  |  | `id`: int |
| `debug expand_variable` | `debug.expandVariable` | Debug: Expand Variable | 変数を展開 |  | read |  |  | `id`: string |
| `debug continue` | `debug.continue` | Debug: Continue | デバッグを続行 |  | write |  | ✓ |  |
| `debug pause` | `debug.pause` | Debug: Pause | デバッグを一時停止 |  | write |  | ✓ |  |
| `debug step_over` | `debug.stepOver` | Debug: Step Over | ステップオーバー |  | write |  | ✓ |  |
| `debug step_into` | `debug.stepInto` | Debug: Step Into | ステップイン |  | write |  | ✓ |  |
| `debug step_out` | `debug.stepOut` | Debug: Step Out | ステップアウト |  | write |  | ✓ |  |
| `debug restart` | `debug.restart` | Debug: Restart | デバッグを再起動 |  | external |  | ✓ |  |
| `debug stop` | `debug.stop` | Debug: Stop | デバッグを終了 |  | write |  | ✓ |  |
| `debug status` | `debug.status` | Debug: Status | デバッグの状態 |  | read |  |  |  |

## board

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `board toggle` | `board.toggle` | Board: Toggle | Mate と IDE を切り替え | ⌃⌘0 | read |  | ✓ |  |

## git

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `git show_changes` | `git.showChanges` | Git: Show Changes | 変更を表示 |  | read |  | ✓ |  |
| `git stage` | `git.stage` | Git: Stage | Stage Changes |  | write | ✓ |  | `path`: string |
| `git unstage` | `git.unstage` | Git: Unstage | Unstage |  | write | ✓ |  | `path`: string |
| `git discard` | `git.discard` | Git: Discard | Discard Changes |  | destructive |  |  | `path`: string<br>`staged?`: bool |
| `git commit` | `git.commit` | Git: Commit | Commit |  | write | ✓ |  | `message`: string |
| `git switch` | `git.switch` | Git: Switch | Switch Branch |  | write | ✓ |  | `name`: string |
| `git branch_create` | `git.branchCreate` | Git: Branch Create | Create Branch |  | write | ✓ |  | `name`: string |
| `git branches` | `git.branches` | Git: Branches | Switch Branch… |  | read |  | ✓ |  |
| `git pull` | `git.pull` | Git: Pull | Pull |  | external |  |  |  |
| `git push` | `git.push` | Git: Push | Push |  | external |  |  |  |
| `git branch_delete` | `git.branchDelete` | Git: Branch Delete | Delete Branch |  | destructive |  |  | `name`: string |
| `git graph` | `git.graph` | Git: Graph | Open Commit Graph |  | additive |  | ✓ |  |
| `git review` | `git.review` | Git: Review | Review the Whole Branch |  | read | ✓ | ✓ | `base?`: string |
| `git stage_patch` | `git.stagePatch` | Git: Stage Patch | Stage Change Block |  | write |  |  | `patch`: string<br>`reverse?`: bool |

## preview

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `preview reload` | `preview.reload` | Preview: Reload | HTML プレビューを再読み込み |  | read |  | ✓ |  |

## state

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `state snapshot` | `state.snapshot` | State: Snapshot | 状態を取得 |  | read | ✓ |  |  |

## worktree

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `worktree create` | `worktree.create` | Worktree: Create | Create Worktree |  | write |  |  | `branch`: string<br>`switch?`: bool |
| `worktree adopt` | `worktree.adopt` | Worktree: Adopt | Merge Worktree |  | write |  | ✓ |  |
| `worktree remove` | `worktree.remove` | Worktree: Remove | Delete Worktree |  | destructive |  | ✓ |  |
| `worktree merge_base` | `worktree.mergeBase` | Worktree: Merge Base | Merge Base Branch |  | write |  | ✓ |  |

## review

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `review threads` | `review.threads` | Review: Threads | レビューコメントを取得 |  | read | ✓ |  | `path?`: string |
| `review comment` | `review.comment` | Review: Comment | レビューコメントを追加 |  | additive | ✓ |  | `path`: string<br>`line`: int<br>`endLine?`: int<br>`body`: string |
| `review suggest` | `review.suggest` | Review: Suggest | 変更を提案 |  | additive | ✓ |  | `path`: string<br>`line`: int<br>`endLine?`: int<br>`replacement`: string<br>`body?`: string |

## shortcut

| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |
|---|---|---|---|---|---|---|---|---|
| `shortcut set` | `shortcut.set` | Shortcut: Set | ショートカットを割り当て |  | write |  |  | `command`: string<br>`shortcut`: string |

## ⌘K だけの行

パレットはコマンドのほかに、引数を決めた次の行も出します。左の形で検索できます (CLI では `key=value` で、key は camelCase のまま渡します: `clair settings set key=softWrap value=true`)。

| ⌘K | 内容 |
|---|---|
| `agent launch <profile>` | エージェントを起動 (`claude`, `codex`, `opencode`, `gemini`, `cursor_agent`, `copilot`, `aider`) |
| `agent chat` | Clair Agent を開く |
| `agent chat fork` | フォーカス中の Claude ターミナルの会話をチャットで開く |
| `settings set <key> on\|off` | トグル設定を切り替える (下表) |
| `settings choose <key> <value>` | 選択式の設定を選ぶ (下表) |
| `settings open <section>` | 設定のセクションを開く (`general`, `ai_providers`, `usage`, `editor`, `terminal`, `notifications`, `mobile`, `updates`, `schedules`) |

### トグル設定 (`settings set`)

| ⌘K | CLI の key | 設定 |
|---|---|---|
| `restore_layout` | `restoreLayout` | 前回のレイアウトを復元 |
| `confirm_close` | `confirmClose` | 閉じる前に確認 |
| `hide_quota` | `hideQuota` | ステータスバーの利用枠を隠す |
| `prevent_sleep_on_battery` | `preventSleepOnBattery` | バッテリー駆動中もエージェント実行中はスリープさせない |
| `format_on_save` | `formatOnSave` | 保存時に整形 |
| `show_whitespace` | `showWhitespace` | 空白文字を表示 |
| `soft_wrap` | `softWrap` | 行の折り返し |
| `terminal_approvals` | `terminalApprovals` | コマンド実行前に確認 |
| `line_numbers` | `lineNumbers` | 行番号を表示 |
| `minimap` | `minimap` | ミニマップを表示 |
| `terminal_cursor_blink` | `terminalCursorBlink` | ターミナルのカーソルを点滅 |
| `notify_enabled` | `notifyEnabled` | 通知を有効にする |
| `notify_on_bell` | `notifyOnBell` | 入力待ち・通知要求で通知 |
| `notify_on_exit` | `notifyOnExit` | 終了で通知 |
| `notify_when_active` | `notifyWhenActive` | Clair が前面のときも通知 |
| `notify_sound` | `notifySound` | 通知のサウンド |
| `auto_equalize` | `autoEqualize` | ペインを均等に再配置 |
| `focus_expand` | `focusExpand` | フォーカスしたペインを拡大 |
| `agent.claude` | `agent.claude` | Claude Code を使う |
| `agent.codex` | `agent.codex` | Codex を使う |
| `agent.opencode` | `agent.opencode` | OpenCode を使う |
| `agent.gemini` | `agent.gemini` | Gemini CLI を使う |
| `agent.cursor_agent` | `agent.cursor-agent` | Cursor CLI を使う |
| `agent.copilot` | `agent.copilot` | GitHub Copilot CLI を使う |
| `agent.aider` | `agent.aider` | Aider を使う |
| `auto_approve.agent.launch` | `autoApprove.agent.launch` | 承認なしで許可: エージェントの起動 |
| `auto_approve.agent.send` | `autoApprove.agent.send` | 承認なしで許可: エージェントへの入力 |
| `auto_approve.diff.close` | `autoApprove.diff.close` | 承認なしで許可: 差分タブを閉じる |
| `auto_approve.file.preview` | `autoApprove.file.preview` | 承認なしで許可: HTML のプレビュー |
| `auto_approve.notice.mark_read` | `autoApprove.notice.markRead` | 承認なしで許可: 通知の既読 |
| `auto_approve.pane.close` | `autoApprove.pane.close` | 承認なしで許可: ペインを閉じる |
| `auto_approve.pane.move` | `autoApprove.pane.move` | 承認なしで許可: ペインの移動 |
| `auto_approve.pane.swap` | `autoApprove.pane.swap` | 承認なしで許可: ペインの入れ替え |
| `auto_approve.tab.close` | `autoApprove.tab.close` | 承認なしで許可: タブを閉じる |
| `auto_approve.todo.update` | `autoApprove.todo.update` | 承認なしで許可: TODO の更新 |
| `auto_approve.tool.add` | `autoApprove.tool.add` | 承認なしで許可: HTML ツールの追加 |
| `auto_approve.tool.open` | `autoApprove.tool.open` | 承認なしで許可: HTML ツールを開く |

### 選択式の設定 (`settings choose`)

| ⌘K | CLI の key | 設定 | value |
|---|---|---|---|
| `agent_tab_preview` | `agentTabPreview` | エージェントタブの画面 | `on_hover`, `always`, `never` |
| `approval_policy` | `approvalPolicy` | 承認ポリシー | `ask_every_time`, `allow_for_session`, `auto_approve` |
| `board.done_days` | `board.doneDays` | Done に出す日数 | `7`, `14`, `30`, `3` |
| `default_agent` | `defaultAgent` | 既定のAgent | `claude`, `codex`, `opencode`, `gemini`, `cursor_agent`, `copilot`, `aider` |
| `default_shell` | `defaultShell` | デフォルトシェル | `/bin/zsh`, `/bin/bash` |
| `editor_font_size` | `editorFontSize` | エディタの文字サイズ | `11`, `12`, `13`, `14`, `16`, `18` |
| `files_exclude` | `filesExclude` | 除外するファイル | `.ds_store` |
| `focus_expand_ratio` | `focusExpandRatio` | 拡大したペインの割合 | `50`, `60`, `70`, `80`, `90` |
| `language` | `language` | 言語 | `english`, `日本語` |
| `preview_font_size` | `previewFontSize` | Markdown プレビューの文字サイズ | `11`, `12`, `13`, `14`, `16`, `18` |
| `project_layout` | `projectLayout` | 新しい Project のレイアウト | `recommended`, `empty` |
| `scrollback_lines` | `scrollbackLines` | スクロールバック | `10000`, `1000`, `5000`, `100000` |
| `tab_width` | `tabWidth` | タブ幅 | `2`, `4`, `8` |
| `terminal_cursor_style` | `terminalCursorStyle` | ターミナルのカーソルの形 | `block`, `bar`, `underline` |
| `terminal_font_size` | `terminalFontSize` | ターミナルの文字サイズ | `11`, `12`, `13`, `14`, `16`, `18` |
