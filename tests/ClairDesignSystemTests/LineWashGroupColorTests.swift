import ClairDesignSystem
import SwiftUI
import XCTest

/// `DesignTokens.Line`, `.Wash` and `.GroupColor`, retyped from ADR-0047 (not from `Color+Tokens.swift`).
final class LineWashGroupColorTests: XCTestCase {
  private typealias RGBACase = (name: String, color: Color, r: Int, g: Int, b: Int, a: Double)

  private static let white = (r: 255, g: 255, b: 255)

  private static let lineCases: [RGBACase] = [
    ("separator", DesignTokens.Line.separator, white.r, white.g, white.b, 0.10),
    ("edge", DesignTokens.Line.edge, white.r, white.g, white.b, 0.16),
    ("focus", DesignTokens.Line.focus, white.r, white.g, white.b, 0.72),
  ]

  private static let washCases: [RGBACase] = [
    ("soft", DesignTokens.Wash.soft, white.r, white.g, white.b, 0.08),
    ("medium", DesignTokens.Wash.medium, white.r, white.g, white.b, 0.12),
    ("strong", DesignTokens.Wash.strong, white.r, white.g, white.b, 0.16),
  ]

  func testLineTokensMatchChecklistRGBA() {
    for c in Self.lineCases {
      assertColor(c.color, matchesRGB: (c.r, c.g, c.b), alpha: c.a, "line.\(c.name)")
    }
    XCTAssertEqual(Self.lineCases.count, 3)
  }

  func testWashTokensMatchChecklistRGBA() {
    for c in Self.washCases {
      assertColor(c.color, matchesRGB: (c.r, c.g, c.b), alpha: c.a, "wash.\(c.name)")
    }
    XCTAssertEqual(Self.washCases.count, 3)
  }

  // MARK: - GroupColor

  func testGroupColorOrderMatchesGroupColorKeys() {
    // `GROUP_COLOR_KEYS` in tokens.ts: blue/green/amber/red/purple/gray.
    XCTAssertEqual(
      DesignTokens.GroupColor.allCases.map(\.rawValue),
      ["blue", "green", "amber", "red", "purple", "gray"]
    )
  }

  func testGroupColorSwatchesMatchChecklistHex() {
    let cases: [(DesignTokens.GroupColor, String)] = [
      (.blue, "#5b88f7"),
      (.green, "#8acb94"),
      (.amber, "#e5c07b"),
      (.red, "#f0a0a6"),
      (.purple, "#c678dd"),
    ]
    for (key, hex) in cases {
      XCTAssertEqual(key.swatchHex, hex, "\(key.rawValue) swatchHex")
      assertColor(key.color, matchesHex: hex, "groupColor.\(key.rawValue)")
    }
  }

  func testGroupColorGrayIsLineEdgeVerbatim() {
    XCTAssertNil(DesignTokens.GroupColor.gray.swatchHex)
    assertColor(
      DesignTokens.GroupColor.gray.color,
      matchesRGB: Self.white,
      alpha: 0.16,
      "groupColor.gray (== line.edge)"
    )
  }

  func testWithAlphaAppliesToColoredSwatchesAndPassesThroughGray() {
    assertColor(DesignTokens.GroupColor.blue.withAlpha(0.14), matchesHex: "#5b88f7", alpha: 0.14, "blue.withAlpha(0.14)")
    assertColor(DesignTokens.GroupColor.red.withAlpha(0.55), matchesHex: "#f0a0a6", alpha: 0.55, "red.withAlpha(0.55)")
    // `gray` has no hex swatch, so `withAlpha` passes it through unchanged
    // regardless of the requested alpha — mirroring `withAlpha`'s
    // `!swatch.startsWith('#')` early return in tokens.ts.
    assertColor(
      DesignTokens.GroupColor.gray.withAlpha(0.9),
      matchesRGB: Self.white,
      alpha: 0.16,
      "gray.withAlpha(0.9) ignores requested alpha"
    )
  }
}
