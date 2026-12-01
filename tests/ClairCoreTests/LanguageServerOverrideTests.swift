import XCTest

@testable import ClairEditorLanguage
@testable import ClairWorkspace

final class LanguageServerOverrideTests: XCTestCase {
  func testParseHonoursQuotes() {
    let c = LanguageServerCommand.parse("/opt/my ls  --stdio 'a b' \"\"")
    XCTAssertEqual(c?.executable, "/opt/my")
    XCTAssertEqual(c?.arguments, ["ls", "--stdio", "a b", ""])
    XCTAssertEqual(LanguageServerCommand.parse("gopls -remote=auto"), LanguageServerCommand(executable: "gopls", arguments: ["-remote=auto"]))
    XCTAssertNil(LanguageServerCommand.parse("   "))
    XCTAssertNil(LanguageServerCommand.parse("gopls 'oops"))
  }

  func testOverrideWinsOverDefault() {
    defer { EditorLanguageID.serverOverrides = [:] }
    XCTAssertEqual(EditorLanguageID.go.languageServer?.executable, "gopls")
    EditorLanguageID.serverOverrides = ["go": "my-gopls --x"]
    XCTAssertEqual(EditorLanguageID.go.languageServer, LanguageServerCommand(executable: "my-gopls", arguments: ["--x"]))
    XCTAssertEqual(EditorLanguageID.rust.languageServer?.executable, "rust-analyzer")
    EditorLanguageID.serverOverrides = ["go": "'"]  // unparsable: falls back to the default
    XCTAssertEqual(EditorLanguageID.go.languageServer?.executable, "gopls")
  }

  func testRecipeLookup() {
    XCTAssertEqual(LanguageServerCommand.installRecipes["gopls"], "go install golang.org/x/tools/gopls@latest")
    XCTAssertNil(LanguageServerCommand.installRecipes["sourcekit-lsp"])
  }

  func testLanguageServerSettingIsUserOnlyAndPersists() throws {
    let cmd = try XCTUnwrap(CommandRegistry.workbench.commands.first { $0.id == "settings.languageServer" })
    XCTAssertFalse(cmd.aiAvailable)
    var s = WorkbenchState()
    s.languageServers["go"] = "my-gopls"
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ls-\(UUID()).json")
    defer { try? FileManager.default.removeItem(at: url) }
    try s.save(to: url)
    XCTAssertEqual(WorkbenchState.restore(from: url, scanFiles: false)?.languageServers, ["go": "my-gopls"])
  }
}
