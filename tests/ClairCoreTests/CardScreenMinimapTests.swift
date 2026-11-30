import CoreGraphics
import Testing

@testable import ClairAppKit

#if os(macOS)
  @Suite
  struct CardScreenMinimapTests {
    @Test func rowsBecomeIndentedBarsCutAtTheMinimapWidth() {
      let cols = CardScreen.minimapColumns
      let bars = CardScreen.bars("ab\n\n  abcd\n" + String(repeating: "x", count: cols + 10))
      #expect(bars.count == 4)
      #expect(bars[0].indent == 0 && bars[0].length == 2 / CGFloat(cols))
      #expect(bars[1].length == 0)
      #expect(bars[2].indent == 2 / CGFloat(cols) && bars[2].length == 4 / CGFloat(cols))
      #expect(bars[3].length == 1)
      #expect(CardScreen.bars("").isEmpty)
    }
  }
#endif
