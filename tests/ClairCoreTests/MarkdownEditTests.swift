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
    XCTAssertEqual(styles("```\n- a\n```"), ["codeBlock ```", "fence ```", "codeBlock - a", "codeBlock ```", "fence ```"])
    XCTAssertEqual(styles("2 * 3 * 4"), [])
    XCTAssertEqual(styles("[仕様](u)"), ["link 仕様", "reveal [", "reveal ](u)"])
    XCTAssertEqual(styles("1. a"), ["item(prefix: 3) 1. a", "sign 1."])
    XCTAssertEqual(styles("## a"), ["heading(2) ## a", "lead ## "])
    XCTAssertEqual(styles("#1 を直す"), [])
  }

  /// What is left to see with the caret (or the selection) at `|`.
  private func seen(_ s: String) -> String {
    let (t, r) = parse(s), out = NSMutableString(string: t)
    for h in MarkdownEdit.hiddenRanges(t, selection: r).reversed() { out.replaceCharacters(in: h, with: "") }
    return out as String
  }

  func testMarksAreOutOfSight() {
    XCTAssertEqual(seen("**太字** *斜体* ~~消す~~ `code`|"), "太字 斜体 消す code")
    XCTAssertEqual(seen("***a***|"), "a")
    XCTAssertEqual(seen("# 見出し\n> 引用 **a**\n- b\n1. c|"), "見出し\n引用 a\n- b\n1. c")
    XCTAssertEqual(seen("**|**"), "****", "nothing written between them yet")
    // A space at the end is on its way to a word: the marks do not come up between two words.
    var typed = "**", shown: [String] = []
    for c in "a b" { typed.append(c); shown.append(seen(typed + "|**")) }
    XCTAssertEqual(shown, ["a", "a ", "a b"])
    XCTAssertEqual(seen("**a ** b|"), "**a ** b", "and left like that it is no bold in the thread either")
    // A link and a fence open up with the caret in them.
    XCTAssertEqual(seen("[仕様](u)|"), "仕様")
    XCTAssertEqual(seen("[仕様](|u)"), "[仕様](u)")
    XCTAssertEqual(seen("[](u) a|"), "[](u) a")
    XCTAssertEqual(seen("```sh\nls|\n```"), "\nls\n")
    XCTAssertEqual(seen("```s|h\nls\n```"), "```sh\nls\n")
  }

  func testCaretStaysOffHiddenMarks() {
    func rest(_ s: String, from: Int, to: Int) -> Int { MarkdownEdit.rest(in: s, from: from, to: to) }
    let t = "ab**cd**ef"  // hidden 2..<4 and 6..<8
    XCTAssertEqual([1, 2, 3, 4, 5].map { rest(t, from: 0, to: $0) }, [1, 2, 2, 2, 5], "an opening mark: outside")
    XCTAssertEqual([6, 7, 8].map { rest(t, from: 0, to: $0) }, [6, 6, 6], "a closing one from the left: inside")
    XCTAssertEqual([7, 8].map { rest(t, from: 10, to: $0) }, [8, 8], "from the right: outside")
    XCTAssertEqual([0, 1, 2].map { rest("> a", from: 3, to: $0) }, [2, 2, 2], "after a quote's mark")
    XCTAssertEqual(rest("[仕様](u)", from: 0, to: 5), 5, "in a link the address is in sight")

    func walk(_ s: String, forward: Bool) -> [Int] {
      var at = forward ? 0 : s.utf16.count, out = [at]
      while forward ? at < s.utf16.count : at > 0, out.count < 20 {
        let next = MarkdownEdit.step(in: s, at: at, forward: forward) ?? rest(s, from: at, to: at + (forward ? 1 : -1))
        if next == at { break }
        at = next; out.append(at)
      }
      return out
    }
    XCTAssertEqual(walk(t, forward: true), [0, 1, 2, 5, 6, 8, 9, 10])
    XCTAssertEqual(walk(t, forward: false), [10, 9, 8, 6, 5, 2, 1, 0])
    XCTAssertEqual(walk("a\n> b", forward: false), [5, 4, 1, 0])
    XCTAssertEqual(walk("a\n> b", forward: true), [0, 1, 4, 5])
  }

  func testDeleteTakesWhatIsSeen() {
    func erase(_ s: String, forward: Bool = false) -> String? {
      let (t, r) = parse(s)
      return show(MarkdownEdit.erase(in: t, selection: r, forward: forward), on: t)
    }
    XCTAssertNil(erase("ab|"))
    XCTAssertNil(erase("**ab|**"))
    XCTAssertEqual(erase("**ab**|"), "**a|**")
    XCTAssertEqual(erase("**a**|"), "**|**")
    XCTAssertEqual(erase("**|**"), "|")
    XCTAssertEqual(erase("x|**ab**", forward: true), "x**|b**")
    XCTAssertEqual(erase("[仕様](u)|"), "[仕|](u)")
    // The mark at the start of a line goes as one, an inner item moves out first.
    XCTAssertEqual(erase("# |a"), "|a")
    XCTAssertEqual(erase("> |a"), "|a")
    XCTAssertEqual(erase("- a\n- |b"), "- a\n|b")
    XCTAssertEqual(erase("- a\n  - |b"), "- a\n- |b")
    XCTAssertEqual(erase("a|\n> b", forward: true), "a|b")
    // A selection takes both marks or neither.
    XCTAssertEqual(erase("a**|bc|**d"), "a|d")
    XCTAssertNil(erase("|a**bc**| d"))
    XCTAssertEqual(erase("a|b**c|d**e"), "a|**d**e")
    XCTAssertEqual(erase("a**b|c**d|e"), "a**b|**e")
    XCTAssertNil(erase("a|b|c"))
    // ⌘B on the words, however the marks were caught.
    for s in ["a |**bc**| d", "a **|bc|** d", "a |**bc|** d", "a **|bc**| d"] {
      let (t, r) = parse(s)
      XCTAssertEqual(MarkdownEdit.settled(in: t, selection: r), NSRange(location: 4, length: 2), s)
    }
    let (t, r) = parse("|**a** b **c|**")
    XCTAssertEqual(MarkdownEdit.settled(in: t, selection: r), NSRange(location: 0, length: t.utf16.count))
  }

  func testLeavingBoldPutsTheSpaceOutside() {
    XCTAssertEqual(apply(.bold, "**a |**"), "**a** |")
    let (t, r) = parse("~~a |~~b")
    XCTAssertEqual(show(MarkdownEdit.leave(in: t, at: r), on: t), "~~a~~ |b")
    XCTAssertNil(MarkdownEdit.leave(in: "**a**", at: NSRange(location: 3, length: 0)))
  }
}
