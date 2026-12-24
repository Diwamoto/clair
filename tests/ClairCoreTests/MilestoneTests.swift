#if os(macOS)
  import AppKit
  import SwiftUI
  import XCTest

  @testable import ClairAppKit

  /// v0.100's ornament. With CLAIR_SNAPSHOT=1 it also draws the pieces: /tmp/cmp/milestone-*.png.
  @MainActor final class MilestoneTests: XCTestCase {
    func testOnlyVersion0100() {
      for v in ["0.100", "0.100.0", "0.100.3", "0.100.0.1575"] { XCTAssertTrue(ClairMilestone.matches(v), v) }
      for v in ["0.99.0", "0.101.0", "0.10.0", "0.1000.0", "1.100.0", "0.0.0", "dev", ""] { XCTAssertFalse(ClairMilestone.matches(v), v) }
    }

    func testSplashShowsOnce() throws {
      let suite = "clair.milestone.test", defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
      defaults.removePersistentDomain(forName: suite)
      defer { defaults.removePersistentDomain(forName: suite) }
      let size = NSSize(width: 1000, height: 640)

      let before = show(MilestoneSplash(version: "0.99.0", defaults: defaults), size)
      XCTAssertFalse(defaults.bool(forKey: MilestoneSplash.shownKey))
      XCTAssertEqual(try alpha(before), 0, "nothing is drawn before 0.100")

      let first = show(MilestoneSplash(version: "0.100.0", defaults: defaults), size)
      XCTAssertTrue(defaults.bool(forKey: MilestoneSplash.shownKey))
      XCTAssertGreaterThan(try alpha(first), 0)
      try shot(first, "splash")

      XCTAssertEqual(try alpha(show(MilestoneSplash(version: "0.100.1", defaults: defaults), size)), 0, "not a second time")

      RunLoop.current.run(until: Date().addingTimeInterval(4))
      XCTAssertEqual(try alpha(first), 0, "it leaves by itself")
    }

    func testDraw() throws {
      try XCTSkipUnless(ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil, "opt-in: set CLAIR_SNAPSHOT=1")
      try shot(show(HStack { FooterVersion(version: "0.99.0"); FooterVersion(version: "0.100.0") }.background(.black), NSSize(width: 240, height: 40)), "footer")
      try shot(show(FooterCard(icon: "arrow.down.circle", title: "Clair 0.100.0") {
        MilestoneFigure().padding(.vertical, 12)
        FooterState(icon: "checkmark", title: "最新の状態です。")
      } actions: { FooterButton(title: "チェンジログを開く") {} }.padding(20).background(.black), NSSize(width: 400, height: 300)), "card")
    }

    private var windows: [NSWindow] = []
    override func tearDown() { windows.forEach { $0.close() }; windows = [] }

    private func show(_ view: some View, _ size: NSSize) -> NSView {
      let win = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false; win.isOpaque = false; win.backgroundColor = .clear
      win.appearance = NSAppearance(named: .darkAqua)
      let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).environment(\.colorScheme, .dark))
      win.contentView = host; win.orderBack(nil); windows.append(win)
      RunLoop.current.run(until: Date().addingTimeInterval(1))
      return host
    }

    private func bitmap(_ v: NSView) throws -> NSBitmapImageRep {
      let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width) * 2, pixelsHigh: Int(v.bounds.height) * 2, bitsPerSample: 8,
                                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
      rep.size = v.bounds.size
      v.cacheDisplay(in: v.bounds, to: rep)
      return rep
    }

    /// How much covers the window near its corner: the splash's dimming, or nothing.
    private func alpha(_ v: NSView) throws -> CGFloat { try XCTUnwrap(bitmap(v).colorAt(x: 20, y: 20)).alphaComponent }

    private func shot(_ v: NSView, _ name: String) throws {
      guard ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil else { return }
      try FileManager.default.createDirectory(atPath: "/tmp/cmp", withIntermediateDirectories: true)
      try XCTUnwrap(bitmap(v).representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/milestone-\(name).png"))
    }
  }
#endif
