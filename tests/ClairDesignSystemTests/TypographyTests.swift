import ClairDesignSystem
import SwiftUI
import XCTest

/// Verifies the type scale against checklist §2.2's `type` table, retyped
/// independently rather than copied from `Typography.swift`.
final class TypographyTests: XCTestCase {
  private struct Expected {
    let size: CGFloat
    let numericWeight: Int
    let weight: Font.Weight
  }

  private static let cases: [(name: String, spec: TypeSpec, expected: Expected)] = [
    ("title", Typography.title, Expected(size: 16, numericWeight: 600, weight: .semibold)),
    ("body", Typography.body, Expected(size: 16, numericWeight: 400, weight: .regular)),
    ("label", Typography.label, Expected(size: 14, numericWeight: 400, weight: .regular)),
    ("labelStrong", Typography.labelStrong, Expected(size: 14, numericWeight: 600, weight: .semibold)),
    ("detail", Typography.detail, Expected(size: 13, numericWeight: 400, weight: .regular)),
    ("detailStrong", Typography.detailStrong, Expected(size: 13, numericWeight: 600, weight: .semibold)),
  ]

  func testTypeScaleMatchesChecklistValues() {
    for c in Self.cases {
      XCTAssertEqual(c.spec.size, c.expected.size, "\(c.name).size")
      XCTAssertEqual(c.spec.numericWeight, c.expected.numericWeight, "\(c.name).numericWeight")
      XCTAssertEqual(c.spec.weight, c.expected.weight, "\(c.name).weight")
    }
  }

  func testFontBuildsForBothFamilies() {
    // Both families must produce distinct, non-crashing Font values; the
    // families themselves (system default vs. monospaced design) are the
    // native equivalent of the `sans`/`mono` CSS stacks (checklist §2.2).
    let sans = Typography.font(Typography.title, family: .sans)
    let mono = Typography.font(Typography.title, family: .mono)
    XCTAssertNotEqual(sans, mono)
  }
}
