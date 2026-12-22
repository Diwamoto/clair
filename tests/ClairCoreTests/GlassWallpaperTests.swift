#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import SwiftUI
  import XCTest

  @MainActor
  final class GlassWallpaperTests: XCTestCase {
    /// The Mate screen's wallpaper draws the whole window's gradients cut to its own frame. The part cut away took the
    /// activity bar's clicks: `clipped()` does not clip hit testing.
    func testWindowWallpaperTakesClicksOnlyInItsOwnFrame() {
      var beside = 0, under = 0
      let size = CGSize(width: 400, height: 200)
      let view = HStack(spacing: 0) {
        Color.gray.frame(width: 100).onTapGesture { beside += 1 }
        Color.gray.onTapGesture { under += 1 }
          .overlay { Color.clear.background { GlassWallpaper(window: size) } }
      }.frame(width: size.width, height: size.height)
      let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.contentView = NSHostingView(rootView: view)
      window.orderFrontRegardless()
      defer { window.close() }
      window.contentView?.layoutSubtreeIfNeeded()
      RunLoop.main.run(until: .now + 0.2)

      click(window, x: 50)
      XCTAssertEqual(beside, 1, "the wallpaper covers what stands beside it")
      click(window, x: 300)
      XCTAssertEqual(under, 0, "the wallpaper lets a click through to the panes under it")
    }

    private func click(_ window: NSWindow, x: CGFloat) {
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        window.sendEvent(NSEvent.mouseEvent(
          with: type, location: CGPoint(x: x, y: 100), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)!)
      }
      RunLoop.main.run(until: .now + 0.2)
    }
  }
#endif
