#if os(macOS)
  import AppKit
  import SwiftUI
  import XCTest

  @testable import ClairAppKit

  /// 「新しい依頼」 opens a bar over a live workbench: the sidebar's search or the editor under it must not get the keyboard,
  /// or a request is typed into them. Renders the real shell, so it lives with the slow tests.
  @MainActor final class MateAskKeyboardFocusTests: XCTestCase {
    func testTheKeyboardStaysInTheBarUntilItCloses() throws {
      setenv("CLAIR_CHANNEL", "dev", 1)
      let base = FileManager.default.temporaryDirectory.appendingPathComponent("mate-ask-\(UUID())/clair").path
      try FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(atPath: (base as NSString).deletingLastPathComponent) }
      let store = ClairWorkbenchStore(persistAt: nil)
      store.run("project.open", ["path": .string(base)])
      let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false
      win.contentView = NSHostingView(rootView: ClairAppShell(store: store).frame(width: 1440, height: 900))
      win.orderBack(nil)
      defer { win.orderOut(nil) }
      func spin(_ t: Double) { RunLoop.current.run(until: Date().addingTimeInterval(t)) }
      func key(_ c: String, _ code: UInt16) throws {
        win.sendEvent(try XCTUnwrap(NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: win.windowNumber, context: nil,
          characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code)))
        spin(0.4)
      }
      spin(1.5)
      func field(_ v: NSView) -> NSTextField? { (v as? NSTextField).flatMap { $0.isEditable ? $0 : nil } ?? v.subviews.lazy.compactMap(field).first }
      let search = try XCTUnwrap(field(try XCTUnwrap(win.contentView)), "the sidebar's search")
      win.makeFirstResponder(search)
      XCTAssertNotNil(search.currentEditor())

      store.run("mate.ask")
      spin(0.6)
      let box = try XCTUnwrap(win.firstResponder as? MateTextView.Editor, "the bar opens with the keyboard")
      try key("\t", 48)
      XCTAssertTrue(win.firstResponder === box, "Tab does not go behind the bar")
      win.makeFirstResponder(search)
      spin(0.2)
      XCTAssertTrue(win.firstResponder === box, "nor does anything under it take the keyboard")

      store.run("palette.commands")
      spin(0.6)
      XCTAssertNotNil((win.firstResponder as? NSTextView)?.delegate as? NSTextField, "a palette over it types in its own field")
      store.run("palette.close")
      spin(0.6)
      XCTAssertTrue(win.firstResponder is MateTextView.Editor, "and gives the keyboard back to the bar")

      try key("\u{1b}", 53)
      XCTAssertFalse(win.firstResponder is MateTextView.Editor)
      win.makeFirstResponder(search)
      spin(0.4)
      XCTAssertNotNil(search.currentEditor(), "closed, it lets go")
    }
  }
#endif
