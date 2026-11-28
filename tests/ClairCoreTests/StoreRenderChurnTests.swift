#if os(macOS)
  import Observation
  import XCTest

  @testable import ClairAppKit
  @testable import ClairEditorCore
  @testable import ClairWorkspace

  /// Every observed `state` write re-renders the whole shell; these paths fire per keystroke, caret move or title frame.
  @MainActor final class StoreRenderChurnTests: XCTestCase {
    /// True when `change` notified a reader of `read`.
    private func notifies(_ read: @escaping () -> Void, _ change: () -> Void) -> Bool {
      final class Flag: @unchecked Sendable { var fired = false }
      let flag = Flag()
      withObservationTracking(read) { flag.fired = true }
      change()
      return flag.fired
    }

    func testCaretAndRepeatedEditsDoNotNotifyStateReaders() throws {
      let store = ClairWorkbenchStore(persistAt: nil)
      let path = store.state.active ?? "a.swift"
      store.state.active = path
      let snapshot = try TextBuffer("let x = 5\n").snapshot

      XCTAssertFalse(notifies({ _ = store.state }) {
        store.editorSelectionChanged(path, TextSelectionSet(cursor: UTF8Offset(4)), in: snapshot)
      })
      XCTAssertEqual(store.state.editorContext?.startColumn, 4, "the registry still sees the caret")

      XCTAssertTrue(notifies({ _ = store.state }) { store.edited(path) }, "the first edit marks the file dirty")
      XCTAssertNil(store.state.editorContext)
      store.editorSelectionChanged(path, TextSelectionSet(cursor: UTF8Offset(5)), in: snapshot)
      XCTAssertFalse(notifies({ _ = store.state }) { store.edited(path) })
      XCTAssertNil(store.state.editorContext)
    }

    func testMenuKeysChangeOnlyWithShortcutsOrLanguage() {
      let store = ClairWorkbenchStore(persistAt: nil)
      XCTAssertFalse(notifies({ _ = store.menuKeys }) { store.state.paneTitles["p#1"] = "✳ x" })
      XCTAssertTrue(notifies({ _ = store.menuKeys }) { store.state.shortcuts["sidebar.toggle"] = "⌃⌘S" })
      XCTAssertEqual(store.menuKeys.shortcuts["sidebar.toggle"], "⌃⌘S")
    }

    func testTitlesAreCoalescedAndKeyedByTheirOwnProject() async throws {
      let store = ClairWorkbenchStore(persistAt: nil)
      for frame in ["◐ build", "◓ build", "◑ build"] { store.title(project: "hidden", pane: 1, frame) }
      XCTAssertNil(store.state.paneTitles["hidden#1"], "applied after the 0.5 s window, not per frame")
      try await Task.sleep(for: .milliseconds(800))
      XCTAssertEqual(store.state.paneTitles["hidden#1"], "◑ build")
      XCTAssertNil(store.state.paneTitles[NotificationLog.paneKey(store.state.project, 1)])
    }
  }
#endif
