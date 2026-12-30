import ClairDesignSystem
import XCTest

/// Verifies radius/spacing/chrome-budget/mobile-metric primitives against
/// checklist §2.3, §2.4 and §2.6.
final class SpacingRadiusTests: XCTestCase {
  func testRadius() {
    XCTAssertEqual([Radius.control, Radius.card, Radius.panel, Radius.pill], [8, 12, 16, 999])
  }

  func testSpacingRowsAndShadows() {
    XCTAssertEqual(Spacing.scale, [4, 8, 12, 16, 24, 32, 48])
    XCTAssertEqual(DesignTokens.Glass.inset, 8)
    XCTAssertEqual([RowHeight.compact, RowHeight.control, RowHeight.large], [24, 32, 48])
    XCTAssertEqual([Elevation.panelRadius, Elevation.panelY, Elevation.overlayRadius, Elevation.overlayY], [6, 4, 24, 16])
  }

  /// Every written gap and padding in the Mac app is on the scale. The status bar and the breadcrumb keep their own (owner,
  /// 2026-12-30): a line there says `// off the scale`.
  func testNoGapIsOffTheScale() throws {
    let kit = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("apps/mac/ClairAppKit")
    let written = /\b(?:spacing: |padding\((?:\.\w+, |\[[^\]]*\], )?)-?(\d+(?:\.\d+)?)\b/
    let scale = Set(Spacing.scale.map(Double.init) + [0])
    var off: [String] = []
    for file in try FileManager.default.contentsOfDirectory(at: kit, includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
      for (n, line) in try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).enumerated()
      where !line.contains("// off the scale") {
        for m in line.matches(of: written) where !scale.contains(Double(m.1)!) { off.append("\(file.lastPathComponent):\(n + 1) \(m.0)") }
      }
    }
    XCTAssertEqual(off, [])
  }

  func testChromeBudgetMatchesChecklist() {
    XCTAssertEqual(ChromeBudget.titlebar, 48)
    XCTAssertEqual(ChromeBudget.cellControl, 38)
    XCTAssertEqual(ChromeBudget.statusBar, 26)
    // §2.4: titlebar (48) + status bar (26) = 74px vertical budget.
    XCTAssertEqual(ChromeBudget.titlebar + ChromeBudget.statusBar, 74)
  }

  func testMobileMetricsMatchChecklist() {
    XCTAssertEqual(MobileMetrics.viewportWidth, 390)
    XCTAssertEqual(MobileMetrics.viewportHeight, 844)
    XCTAssertEqual(MobileMetrics.statusBarInset, 54)
    XCTAssertEqual(MobileMetrics.tabBarHeight, 78)
    XCTAssertEqual(MobileMetrics.gutter, 16)
    XCTAssertEqual(MobileMetrics.touchTarget, 44)
  }

  func testMobileRadiusDiffersFromDesktopRadius() {
    // §2.6: mobile uses card 10 / button+field 8, its own rule — these must not be aliased together.
    XCTAssertEqual(MobileMetrics.Radius.card, 10)
    XCTAssertEqual(MobileMetrics.Radius.button, 8)
    XCTAssertEqual(MobileMetrics.Radius.field, 8)
  }
}
