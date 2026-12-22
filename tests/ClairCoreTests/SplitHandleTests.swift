#if os(macOS)
  import AppKit
  import XCTest

  @testable import ClairAppKit

  /// A divider's drag only moves its line; the size is applied once, on release, inside the limits.
  @MainActor
  final class SplitHandleTests: XCTestCase {
    private var applied: [Double] = []

    private func handle() -> (NSWindow, SplitHandle.Handle) {
      let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false
      win.contentView?.wantsLayer = true
      let v = SplitHandle.Handle(frame: NSRect(x: 197, y: 0, width: 6, height: 300))
      v.parent = .init(horizontal: true, ratio: 200, total: 1, limits: 140...300, onRatio: { self.applied.append($0) })
      win.contentView?.addSubview(v)
      return (win, v)
    }

    private func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ win: NSWindow) throws -> NSEvent {
      try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 50), modifierFlags: [], timestamp: 0,
        windowNumber: win.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }

    func testDragAppliesOnceOnRelease() throws {
      let (win, v) = handle()
      v.mouseDown(with: try mouse(.leftMouseDown, 200, win))
      v.mouseDragged(with: try mouse(.leftMouseDragged, 230, win))
      XCTAssertEqual(v.line?.frame, CGRect(x: 229, y: 0, width: 2, height: 300))
      v.mouseDragged(with: try mouse(.leftMouseDragged, 390, win))
      XCTAssertEqual(v.line?.frame.midX, 300, "the line stops at the limit")
      XCTAssertEqual(applied, [])
      v.mouseUp(with: try mouse(.leftMouseUp, 390, win))
      XCTAssertEqual(applied, [300])
      XCTAssertNil(v.line)
    }

    func testAClickOrARemovedDividerAppliesNothing() throws {
      let (win, v) = handle()
      v.mouseDown(with: try mouse(.leftMouseDown, 200, win))
      v.mouseUp(with: try mouse(.leftMouseUp, 200, win))
      v.mouseDown(with: try mouse(.leftMouseDown, 200, win))
      v.mouseDragged(with: try mouse(.leftMouseDragged, 230, win))
      v.removeFromSuperview()
      XCTAssertNil(v.line)
      v.mouseUp(with: try mouse(.leftMouseUp, 230, win))
      XCTAssertEqual(applied, [])
    }
  }
#endif
