import ClairShared

// `docs/commands.md` is this output; `CommandReferenceTests` fails when the file falls behind the registry.
// Regenerate: `CLAIR_UPDATE_DOCS=1 swift test --filter CommandReferenceTests`.
extension CommandRegistry {
  public func referenceMarkdown() -> String {
    func cell(_ s: String) -> String { s.replacingOccurrences(of: "|", with: "\\|") }
    func param(_ p: CommandParam) -> String {
      let values = p.allowed.map { $0.count <= 6 ? " (\($0.joined(separator: " / ")))" : " (\($0.count) 種)" } ?? ""
      return "`\(p.name)\(p.required ? "" : "?")`: \(p.kind.rawValue)\(values)"
    }
    var out = """
      # Clair コマンド一覧

      <!-- Generated from CommandRegistry.workbench (packages/ClairWorkspace/CommandReference.swift). Do not edit by hand:
           CLAIR_UPDATE_DOCS=1 swift test --filter CommandReferenceTests -->

      Clair の操作はすべて Command Registry (ADR-0007) のコマンドです。同じコマンドを次の入口から実行できます。

      - **⌘K コマンドパレット**: 英語名・日本語名・サブコマンド (下表のコマンド列) のどれでも検索できます。UI 言語が日本語でも英語のサブコマンドで引けます。
      - **CLI**: `clair <コマンド列> [key=value …]` (サブコマンドは snake_case だけ。点区切りの ID `clair pane.splitRight` も通ります) (例: `clair pane split_right`, `clair tab open path=README.md`)。
      - **MCP**: AI 列が ✓ のコマンドは MCP ツールとして agent に公開されます (名前は ID の `.` を `_` にしたもの: `pane.splitRight` → `mcp__clair__pane_splitRight`)。

      列の意味: **⌘K** はパレットに出るか (必須引数があるものは出ません)、**リスク** は read < additive < write < destructive < external
      (destructive 以上は実行前に確認)、**引数** の `?` は省略可。


      """
    var groups: [String] = []
    for d in commands {
      let g = String(d.id.split(separator: ".")[0])
      if !groups.contains(g) { groups.append(g) }
    }
    for g in groups {
      out += "## \(g)\n\n| コマンド | ID | English | 日本語 | ショートカット | リスク | AI | ⌘K | 引数 |\n|---|---|---|---|---|---|---|---|---|\n"
      for d in commands where d.id.split(separator: ".")[0] == g {
        let row = [
          "`\(PaletteItem.subcommand(d.id))`", "`\(d.id)`", d.englishName, d.title, d.shortcut ?? "", "\(d.risk)", d.aiAvailable ? "✓" : "", d.inPalette ? "✓" : "",
          d.params.map(param).joined(separator: "<br>"),
        ]
        out += "| " + row.map(cell).joined(separator: " | ") + " |\n"
      }
      out += "\n"
    }
    out += """
      ## ⌘K だけの行

      パレットはコマンドのほかに、引数を決めた次の行も出します。左の形で検索できます (CLI では `key=value` で、key は camelCase のまま渡します: `clair settings set key=softWrap value=true`)。

      | ⌘K | 内容 |
      |---|---|
      | `agent launch <profile>` | エージェントを起動 (\(AgentProfile.all.map { "`\(PaletteItem.snake($0.id))`" }.joined(separator: ", "))) |
      | `agent chat` | Clair Agent を開く |
      | `agent chat fork` | フォーカス中の Claude ターミナルの会話をチャットで開く |
      | `settings set <key> on\\|off` | トグル設定を切り替える (下表) |
      | `settings choose <key> <value>` | 選択式の設定を選ぶ (下表) |
      | `settings open <section>` | 設定のセクションを開く (\(WorkbenchState.sections.map { "`\(PaletteItem.slugToken($0))`" }.joined(separator: ", "))) |

      ### トグル設定 (`settings set`)

      | ⌘K | CLI の key | 設定 |
      |---|---|---|

      """
    let t = WorkbenchState.settingTitles
    for k in WorkbenchState.toggleKeys { out += "| `\(PaletteItem.snake(k))` | `\(k)` | \(cell(t[k] ?? k)) |\n" }
    out += "\n### 選択式の設定 (`settings choose`)\n\n| ⌘K | CLI の key | 設定 | value |\n|---|---|---|---|\n"
    for k in WorkbenchState.choiceOptions.keys.sorted() {
      let values = WorkbenchState.choiceOptions[k]!.map { "`\(PaletteItem.slugToken($0))`" }.joined(separator: ", ")
      out += "| `\(PaletteItem.snake(k))` | `\(k)` | \(cell(t[k] ?? k)) | \(values) |\n"
    }
    return out
  }
}
