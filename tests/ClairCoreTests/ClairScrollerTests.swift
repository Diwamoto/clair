#if os(macOS)
  import AppKit
  import SwiftUI
  import XCTest

  @testable import ClairAppKit

  @MainActor
  final class ClairScrollerTests: XCTestCase {
    func testStaysAnOverlayWhereTheSystemAlwaysShowsScrollBars() throws {
      let view = ScrollView { LazyVStack { Color.red.frame(height: 2000) }.clairScroller() }.defaultScrollAnchor(.bottom)
      let host = NSHostingView(rootView: view.frame(width: 200, height: 200))
      let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false
      win.contentView = host
      defer { win.close() }
      host.layoutSubtreeIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.1))
      func find(_ v: NSView) -> NSScrollView? { v as? NSScrollView ?? v.subviews.lazy.compactMap(find).first }
      let scroll = try XCTUnwrap(find(host))
      XCTAssertTrue(scroll.verticalScroller is ClairScroller)
      XCTAssertEqual(scroll.scrollerStyle, .overlay)
      scroll.scrollerStyle = .legacy  // the system style for a mouse, however it gets set
      XCTAssertEqual(scroll.scrollerStyle, .overlay)
      XCTAssertTrue(scroll.verticalScroller is ClairScroller)
      XCTAssertTrue(scroll.autohidesScrollers)
    }
  }
#endif
