#if os(macOS)
  import XCTest

  @testable import ClairAppKit
  @testable import ClairWorkspace

  /// ⌘R on a focused HTML preview reloads that pane only; any other focus keeps Restart Window.
  @MainActor final class HTMLPreviewReloadTests: XCTestCase {
    func testReloadsOnlyAFocusedHTMLPreview() throws {
      let store = ClairWorkbenchStore(persistAt: nil)
      store.state.active = "page.html"
      guard case .success(.pane(let pane)) = store.run("editor.markdownPreview") else { return XCTFail("no preview pane") }
      _ = store.run("pane.focus", ["id": .int(pane)])
      let before = HTMLPreviewReload.shared.tokens[pane] ?? 0
      XCTAssertTrue(store.reloadFocusedHTMLPreview())
      XCTAssertEqual(HTMLPreviewReload.shared.tokens[pane], before + 1)

      store.state.previews[pane] = "notes.md"
      XCTAssertFalse(store.reloadFocusedHTMLPreview(), "a Markdown preview restarts the window as before")
      store.state.previews[pane] = "page.htm"
      _ = store.run("pane.focus", ["id": .int(try XCTUnwrap(store.state.tree.leaves.first { $0.kind == .editor }).id)])
      XCTAssertNotEqual(store.state.tree.focused, pane)
      XCTAssertFalse(store.reloadFocusedHTMLPreview(), "the editor beside it restarts the window as before")
    }
  }
#endif
