#if os(macOS)
  import AppKit
  import XCTest

  @testable import ClairAppKit

  /// Clicks, drags and the slider in the image preview, on a 1600 × 1000 picture in a 432 × 332 pane (whole at 25%).
  @MainActor
  final class ImagePreviewTests: XCTestCase {
    private let zoom = ImageZoom()

    private func preview(_ size: NSSize = NSSize(width: 1600, height: 1000)) -> (NSWindow, ImageZoomView) {
      let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 432, height: 332), styleMask: [.borderless], backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false
      let v = ImageZoomView(zoom: zoom)
      v.frame = NSRect(x: 0, y: 0, width: 432, height: 332)
      win.contentView?.addSubview(v)
      v.show(NSImage(size: size, flipped: false) { NSColor.red.setFill(); $0.fill(); return true }, label: "a.png")
      v.layoutSubtreeIfNeeded()
      return (win, v)
    }

    private func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, _ win: NSWindow) throws -> NSEvent {
      try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: 0,
        windowNumber: win.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }

    private func click(_ x: CGFloat, _ y: CGFloat, _ win: NSWindow, _ v: ImageZoomView) throws {
      v.mouseDown(with: try mouse(.leftMouseDown, x, y, win))
      v.mouseUp(with: try mouse(.leftMouseUp, x, y, win))
    }

    func testOpensWholeAndCentredNeverAboveItsOwnSize() throws {
      let (_, large) = preview()
      XCTAssertEqual(zoom.scale, 0.25, accuracy: 0.001)
      XCTAssertEqual(large.contentView.bounds.midX, 800, accuracy: 1)
      XCTAssertEqual(large.contentView.bounds.midY, 500, accuracy: 1)
      let (win, small) = preview(NSSize(width: 100, height: 50))
      XCTAssertEqual(zoom.scale, 1)
      try click(216, 166, win, small)
      XCTAssertEqual(zoom.scale, 2, "already at its own size, a click doubles it")
    }

    func testAClickZoomsInOnThePointAndAClickAgainGoesBack() throws {
      let (win, v) = preview()
      var focused = 0
      v.onFocus = { focused += 1 }
      try click(4, 4, win, v)
      XCTAssertEqual(zoom.scale, 0.25, accuracy: 0.001, "beside the picture only focuses the pane")
      // 100 pt right of the middle at 25% is the picture's x = 1200.
      try click(316, 166, win, v)
      XCTAssertEqual(zoom.scale, 1, accuracy: 0.001)
      XCTAssertTrue(v.contentView.bounds.contains(NSPoint(x: 1200, y: 500)))
      XCTAssertEqual(v.convert(NSPoint(x: 1200, y: 500), from: v.documentView).x, 316, accuracy: 2, "the point stays under the pointer")
      try click(200, 100, win, v)
      XCTAssertEqual(zoom.scale, 0.25, accuracy: 0.001)
      XCTAssertEqual(focused, 3)
    }

    func testADragMovesTheZoomedPictureAndStopsAtItsEdge() throws {
      let (win, v) = preview()
      v.setZoom(2)
      let from = v.contentView.bounds.origin
      v.mouseDown(with: try mouse(.leftMouseDown, 200, 150, win))
      v.mouseDragged(with: try mouse(.leftMouseDragged, 240, 130, win))
      XCTAssertEqual(v.contentView.bounds.origin.x, from.x - 20, accuracy: 0.6)
      XCTAssertEqual(v.contentView.bounds.origin.y, from.y + 10, accuracy: 0.6)
      v.mouseDragged(with: try mouse(.leftMouseDragged, 9000, 130, win))
      XCTAssertEqual(v.contentView.bounds.minX, 0, accuracy: 0.6)
      v.mouseUp(with: try mouse(.leftMouseUp, 9000, 130, win))
      XCTAssertEqual(zoom.scale, 2, "the end of a drag is not a click")
    }

    func testTheSliderStaysInRangeAndAResizeKeepsTheWholePictureWhole() {
      let (_, v) = preview()
      v.setZoom(100)
      XCTAssertEqual(zoom.scale, ImageZoom.maxScale)
      XCTAssertEqual(v.scrollerStyle, .overlay)
      XCTAssertEqual(v.contentView.frame.size, v.frame.size, "the scrollers lie over the picture")
      v.setZoom(0.01)
      XCTAssertEqual(zoom.scale, 0.25, accuracy: 0.001)
      v.setFrameSize(NSSize(width: 832, height: 632))
      v.layoutSubtreeIfNeeded()
      XCTAssertEqual(zoom.scale, 0.5, accuracy: 0.001)
      v.setZoom(1)
      v.setFrameSize(NSSize(width: 432, height: 332))
      v.layoutSubtreeIfNeeded()
      XCTAssertEqual(zoom.scale, 1, accuracy: 0.001, "a zoomed picture keeps its scale")
      XCTAssertEqual(zoom.fit, 0.25, accuracy: 0.001)
    }
  }
#endif
