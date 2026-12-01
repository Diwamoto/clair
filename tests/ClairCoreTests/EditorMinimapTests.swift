import CoreGraphics
import Testing

@testable import ClairEditorView

@Suite
struct EditorMinimapTests {
  @Test func barsBreakAtBlanksAndKindChangesAndStopAtTheColumnLimit() {
    // "let x = 1": `let` is a keyword (bytes 0..<3), the rest plain.
    let bars = EditorMinimap.bars("  let x = 1") { $0 >= 2 && $0 < 5 ? .keyword : nil }
    #expect(bars == [
      MinimapBar(start: 2, end: 5, kind: .keyword), MinimapBar(start: 6, end: 7, kind: nil),
      MinimapBar(start: 8, end: 9, kind: nil), MinimapBar(start: 10, end: 11, kind: nil),
    ])
    // A tab advances to the next multiple of 4; multi-byte characters take one column.
    #expect(EditorMinimap.bars("\tあい") { _ in nil } == [MinimapBar(start: 4, end: 6, kind: nil)])
    let long = EditorMinimap.bars(Substring(String(repeating: "x", count: 500))) { _ in nil }
    #expect(long == [MinimapBar(start: 0, end: EditorMinimap.columns, kind: nil)])
  }

  @Test func windowSlidesWithScrollOnlyWhenTheDocumentOverflows() {
    #expect(EditorMinimap.firstRow(topRow: 50, maxTopRow: 99, totalRows: 100, capacity: 300) == 0)
    #expect(EditorMinimap.firstRow(topRow: 0, maxTopRow: 999, totalRows: 1000, capacity: 300) == 0)
    #expect(EditorMinimap.firstRow(topRow: 999, maxTopRow: 999, totalRows: 1000, capacity: 300) == 700)
    #expect(EditorMinimap.firstRow(topRow: 2000, maxTopRow: 999, totalRows: 1000, capacity: 300) == 700)
  }
}
