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

  /// A Japanese UI still finds every ⌘K row by its English slug.
  func testJapaneseUIMatchesEnglishSlugs() {
    let saved = ClairLanguage.current
    ClairLanguage.current = .japanese
    defer { ClairLanguage.current = saved }
    let state = WorkbenchState()
    func ids(_ q: String) -> [String] { CommandRegistry.workbench.paletteItems(.commands, query: q, state: state).map(\.slug) }
    XCTAssertTrue(ids("settings.set softWrap").contains { $0.hasPrefix("settings.set softWrap ") })
    XCTAssertTrue(ids("soft wrap").contains { $0.hasPrefix("settings.set softWrap ") })
    XCTAssertTrue(ids("open general").contains("settings.open general"))
    XCTAssertTrue(ids("tab layout vertical").contains("settings.choose tabLayout vertical"))
    XCTAssertTrue(ids("agent.launch claude").contains("agent.launch claude"))
    XCTAssertTrue(ids("pane.splitRight").contains("pane.splitRight"))
    XCTAssertTrue(ids("ペインを右に分割").contains("pane.splitRight"))
  }
}
