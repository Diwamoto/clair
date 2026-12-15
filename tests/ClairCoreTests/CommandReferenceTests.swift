import ClairShared
import Foundation
import XCTest
@testable import ClairWorkspace

final class CommandReferenceTests: XCTestCase {
  /// `docs/commands.md` is the registry's own reference; `CLAIR_UPDATE_DOCS=1` rewrites it.
  func testDocsMatchRegistry() throws {
    let doc = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../docs/commands.md").standardized
    let generated = CommandRegistry.workbench.referenceMarkdown()
    if ProcessInfo.processInfo.environment["CLAIR_UPDATE_DOCS"] != nil {
      try generated.write(to: doc, atomically: true, encoding: .utf8)
    }
    XCTAssertEqual(try String(contentsOf: doc, encoding: .utf8), generated,
                   "docs/commands.md is stale: CLAIR_UPDATE_DOCS=1 swift test --filter CommandReferenceTests")
  }

  /// A Japanese UI still finds every ⌘K row by its English snake_case subcommand.
  func testJapaneseUIMatchesEnglishSlugs() {
    let saved = ClairLanguage.current
    ClairLanguage.current = .japanese
    defer { ClairLanguage.current = saved }
    let state = WorkbenchState()
    func ids(_ q: String) -> [String] { CommandRegistry.workbench.paletteItems(.commands, query: q, state: state).map(\.slug) }
    XCTAssertTrue(ids("settings set soft_wrap").contains { $0.hasPrefix("settings set soft_wrap ") })
    XCTAssertTrue(ids("soft wrap").contains { $0.hasPrefix("settings set soft_wrap ") })
    XCTAssertTrue(ids("open general").contains("settings open general"))
    XCTAssertTrue(ids("agent tab preview always").contains("settings choose agent_tab_preview always"))
    XCTAssertTrue(ids("agent launch claude").contains("agent launch claude"))
    XCTAssertTrue(ids("pane split_right").contains("pane split_right"))
    XCTAssertTrue(ids("ペインを右に分割").contains("pane split_right"))
  }

  /// Every command runs as `clair <snake_case subcommand>`, three words included.
  func testCLIParsesEverySubcommand() {
    for d in CommandRegistry.workbench.commands {
      XCTAssertEqual(WorkbenchCLI.parse(PaletteItem.subcommand(d.id).split(separator: " ").map(String.init))?.command, d.id)
    }
    XCTAssertEqual(WorkbenchCLI.parse(["agent", "report", "state=idle"])?.command, "agent.report")
    XCTAssertNil(WorkbenchCLI.parse(["agent.report", "state=idle"]))
    XCTAssertNil(WorkbenchCLI.parse(["pane", "splitRight"]))
    XCTAssertEqual(WorkbenchCLI.parse(["claude_plugin", "install"])?.command, "claudePlugin.install")
    XCTAssertEqual(PaletteItem.subcommand("agent.editAgentsMd"), "agent edit_agents_md")
    XCTAssertEqual(PaletteItem.slugToken("AIプロバイダー"), "ai_providers")
  }
}
