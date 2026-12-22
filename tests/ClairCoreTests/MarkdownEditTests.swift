import XCTest

@testable import ClairWorkspace

final class MarkdownEditTests: XCTestCase {
  /// `|` marks the caret, or the two ends of the selection.
  private func parse(_ s: String) -> (String, NSRange) {
    let p = s.components(separatedBy: "|"), at = p[0].utf16.count
    return (p.joined(), NSRange(location: at, length: p.count == 3 ? p[1].utf16.count : 0))
  }

  private func show(_ e: MarkdownEdit.Edit?, on text: String) -> String? {
    guard let e else { return nil }
    let s = NSMutableString(string: (text as NSString).replacingCharacters(in: e.range, with: e.text))
    if e.selection.length > 0 { s.insert("|", at: NSMaxRange(e.selection)) }
    s.insert("|", at: e.selection.location)
    return s as String
  }

  private func apply(_ f: MarkdownEdit.Format, _ s: String) -> String? {
    let (t, r) = parse(s)
    return show(MarkdownEdit.apply(f, to: t, selection: r), on: t)
  }

  private func newline(_ s: String) -> String? {
    let (t, r) = parse(s)
    return show(MarkdownEdit.newline(in: t, selection: r), on: t)
  }

  private func indent(_ s: String, out: Bool = false) -> String? {
    let (t, r) = parse(s)
    return show(MarkdownEdit.indent(in: t, selection: r, out: out), on: t)
  }

  func testMarksAroundWords() {
    XCTAssertEqual(apply(.bold, "急いで|直して|ほしい"), "急いで**|直して|**ほしい")
    XCTAssertEqual(apply(.bold, "急いで**|直して|**ほしい"), "急いで|直して|ほしい")
    XCTAssertEqual(apply(.bold, "|**直して**|"), "|直して|")
    XCTAssertEqual(apply(.bold, "a| b |c"), "a **|b|** c")
    XCTAssertEqual(apply(.strike, "|a|"), "~~|a|~~")
    XCTAssertEqual(apply(.code, "|a|"), "`|a|`")
    XCTAssertEqual(apply(.bold, "👍|a|"), "👍**|a|**")
    // Bold and italic share `*`.
    XCTAssertEqual(apply(.italic, "**|a|**"), "***|a|***")
    XCTAssertEqual(apply(.italic, "***|a|***"), "**|a|**")
    XCTAssertEqual(apply(.bold, "*|a|*"), "***|a|***")
    // Nothing selected: type between the marks, press again to leave them or to take them back.
    XCTAssertEqual(apply(.bold, "a|"), "a**|**")
    XCTAssertEqual(apply(.bold, "a**b|**"), "a**b**|")
    XCTAssertEqual(apply(.bold, "a**|**"), "a|")
    // Each line its own, after its list mark.
    XCTAssertEqual(apply(.bold, "|- a\n\n- b|"), "|- **a**\n\n- **b**|")
    XCTAssertEqual(apply(.bold, "|- **a**\n\n- **b**|"), "|- a\n\n- b|")
  }

  func testLinkAndCode() {
    XCTAssertEqual(apply(.link, "|"), "[|]()")
    XCTAssertEqual(apply(.link, "|仕様|"), "[仕様](|)")
    XCTAssertEqual(apply(.link, "|https://a.b/|"), "[|](https://a.b/)")
    XCTAssertEqual(apply(.codeBlock, "見て|"), "見て\n```\n|\n```")
    XCTAssertEqual(apply(.code, "|a\nb|"), "```\n|a\nb|\n```")
  }

  func testLists() {
    XCTAssertEqual(apply(.bullet, "|"), "- |")
    XCTAssertEqual(apply(.bullet, "前\n直|して\n後"), "前\n- 直|して\n後")
    XCTAssertEqual(apply(.bullet, "- 直|して"), "直|して")
    XCTAssertEqual(apply(.ordered, "|a\n\nb|"), "|1. a\n\n2. b|")
    XCTAssertEqual(apply(.bullet, "|1. a\n2. b|"), "|- a\n- b|")
    XCTAssertEqual(apply(.quote, "|a\nb|"), "|> a\n> b|")
  }

  func testLineBreakGoesOnWithTheList() {
    XCTAssertEqual(newline("- a|"), "- a\n- |")
    XCTAssertEqual(newline("  9. a|b"), "  9. a\n  10. |b")
    XCTAssertEqual(newline("> a|"), "> a\n> |")
    XCTAssertEqual(newline("- a\n- |"), "- a\n|", "an empty item ends the list")
    XCTAssertNil(newline("ただの文|"))
    XCTAssertNil(newline("|- a"))
    XCTAssertNil(newline("```\n- a|"), "code is left as typed")
    XCTAssertEqual(indent("- a\n- b|"), "- a\n  - b|")
    XCTAssertEqual(indent("- a\n  - b|", out: true), "- a\n- b|")
    XCTAssertNil(indent("a|"))
  }

  func testSpans() {
    func styles(_ t: String) -> [String] { MarkdownEdit.spans(t).map { "\($0.style) \((t as NSString).substring(with: $0.range))" } }
    XCTAssertEqual(styles("**太字**と*斜体*"), ["bold 太字", "mark **", "mark **", "italic 斜体", "mark *", "mark *"])
    XCTAssertEqual(styles("- a"), ["item(prefix: 2) - a", "bullet -"])
    XCTAssertEqual(styles("`**a**`"), ["code `**a**`", "mark `", "mark `"], "no emphasis inside code")
    XCTAssertEqual(styles("```\n- a\n```"), ["codeBlock ```", "mark ```", "codeBlock - a", "codeBlock ```", "mark ```"])
    XCTAssertEqual(styles("2 * 3 * 4"), [])
    XCTAssertEqual(styles("[仕様](u)"), ["link 仕様", "mark [", "mark ](u)"])
  }
}
