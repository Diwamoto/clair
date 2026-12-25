#if os(macOS)
  import AppKit
  import SwiftUI
  import XCTest
  import ClairEditorView
  import ClairWorkspace

  @testable import ClairAppKit

  /// Settings opens beside a live workbench. Its editor kept first responder, so Esc never reached settings (and typing
  /// went into the file). Renders the real shell, so it lives with the slow tests.
  @MainActor final class SettingsKeyboardFocusTests: XCTestCase {
    func testEscClosesSettingsAndTheEditorGetsTheKeyboardBack() throws {
      setenv("CLAIR_CHANNEL", "dev", 1)
      let base = FileManager.default.temporaryDirectory.appendingPathComponent("settings-esc-\(UUID())/clair").path
      try FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(atPath: (base as NSString).deletingLastPathComponent) }
      try "let a = 1\n".write(toFile: base + "/a.swift", atomically: true, encoding: .utf8)
      let store = ClairWorkbenchStore(persistAt: nil)
      store.run("settings.choose", ["key": .string("projectLayout"), "value": .string("空")])  // no terminal to take the keyboard
      store.run("project.open", ["path": .string(base)])
      RunLoop.current.run(until: Date().addingTimeInterval(1.5))  // the file scan is async
      XCTAssertNoThrow(try store.run("tab.open", ["path": .string("a.swift")]).get())
      let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
      win.contentView = NSHostingView(rootView: ClairAppShell(store: store).frame(width: 1440, height: 900))
      win.orderBack(nil)
      defer { win.orderOut(nil) }
      RunLoop.current.run(until: Date().addingTimeInterval(2))
      XCTAssertTrue(win.firstResponder is ClairEditorView)

      // A settings change rebuilds the editor (new font); the rebuilt one must not take the keyboard back either.
      // 使用状況 is the same settings state drawn as a modal, with its own ✕.
      for (section, change) in [("エディタ", {}), ("エディタ", { store.run("settings.choose", ["key": .string("editorFontSize"), "value": .string("14")]) }),
                                (WorkbenchState.usageSection, {})] as [(String, () -> Void)] {
        store.run("settings.open", ["section": .string(section)])
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        change()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        for type in [NSEvent.EventType.keyDown, .keyUp] {
          win.sendEvent(try XCTUnwrap(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: win.windowNumber, context: nil,
            characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)))
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        XCTAssertFalse(store.state.settingsOpen, "Esc closes settings")
        XCTAssertTrue(win.firstResponder is ClairEditorView, "the focused pane gets the keyboard back")
      }

      // A click on a pane beside settings takes the keyboard there: Esc is the pane's, and settings stays.
      store.run("settings.open", ["section": .string("エディタ")])
      RunLoop.current.run(until: Date().addingTimeInterval(1))
      XCTAssertFalse(win.firstResponder is ClairEditorView)
      func editor(_ v: NSView) -> ClairEditorView? { v as? ClairEditorView ?? v.subviews.lazy.compactMap(editor).first }
      win.makeFirstResponder(try XCTUnwrap(editor(try XCTUnwrap(win.contentView))))
      RunLoop.current.run(until: Date().addingTimeInterval(0.5))
      win.sendEvent(try XCTUnwrap(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: win.windowNumber, context: nil,
        characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)))
      RunLoop.current.run(until: Date().addingTimeInterval(0.5))
      XCTAssertTrue(store.state.settingsOpen)
      XCTAssertTrue(win.firstResponder is ClairEditorView)
    }
  }
#endif
