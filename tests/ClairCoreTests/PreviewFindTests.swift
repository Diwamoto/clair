#if os(macOS)
  import ClairWorkspace
  import XCTest

  @testable import ClairAppKit

  @MainActor final class PreviewFindTests: XCTestCase {
    func testRangesAreCaseInsensitiveAndDoNotOverlap() {
      let text = "Beta beta BETAbeta"
      XCTAssertEqual(PaneFind.ranges(of: "beta", in: text).map { String(text[$0]) }, ["Beta", "beta", "BETA", "beta"])
      XCTAssertEqual(PaneFind.ranges(of: "aa", in: "aaa").count, 1)
      XCTAssertTrue(PaneFind.ranges(of: "", in: "abc").isEmpty)
    }

    func testMarkdownSearchesWhatIsShownNotTheSource() {
      // `**` and the link target are not drawn, so they are not found; the drawn text is.
      XCTAssertEqual(MarkdownBlockView.texts(of: .paragraph("a **bold** [link](https://x.test)")), ["a bold link"])
      XCTAssertEqual(MarkdownBlockView.matches("x.test", in: .paragraph("[link](https://x.test)")), 0)
      // Table texts run header first, then row by row: the order `seg` counts in.
      XCTAssertEqual(MarkdownBlockView.texts(of: .table(header: ["A", "B"], rows: [["c", "*d*"]])), ["A", "B", "c", "d"])
      XCTAssertEqual(MarkdownBlockView.matches("ab", in: .code(language: "swift", text: "ab AB")), 2)
      XCTAssertEqual(MarkdownBlockView.texts(of: .rule), [])
    }

    func testSelectedMatchStaysInRangeAfterAnEditRemovesMatches() {
      var e = PaneFind.Entry()
      e.selected = 7
      XCTAssertEqual(PaneFind.current(e, total: 3), 2)
      XCTAssertNil(PaneFind.current(e, total: 0))
    }
  }
#endif
