import Foundation

/// Formatting in the box a request to a Mate is written in (owner, 2026-12-22: Slack's format strip). The words stay
/// Markdown, which is what a Mate reads and the thread draws: a button writes the marks, and `spans` says how to show them
/// while they are typed. Ranges are UTF-16, as `NSTextView` counts.
public enum MarkdownEdit {
  public enum Format: CaseIterable, Sendable { case bold, italic, strike, link, ordered, bullet, quote, code, codeBlock }

  /// Replace `range` with `text`, then select `selection`.
  public struct Edit: Equatable, Sendable {
    public let range: NSRange
    public let text: String
    public let selection: NSRange
    public init(range: NSRange, text: String, selection: NSRange) { self.range = range; self.text = text; self.selection = selection }
  }

  public static func apply(_ format: Format, to text: String, selection: NSRange) -> Edit {
    switch format {
    case .bold: inline("**", text as NSString, selection)
    // `*`, not `_`: Markdown ignores `_` inside a run of letters, which Japanese (no spaces) always is.
    case .italic: inline("*", text as NSString, selection)
    case .strike: inline("~~", text as NSString, selection)
    case .code: (text as NSString).substring(with: selection).contains("\n") ? codeBlock(text as NSString, selection) : inline("`", text as NSString, selection)
    case .codeBlock: codeBlock(text as NSString, selection)
    case .link: link(text as NSString, selection)
    case .bullet, .ordered, .quote: lines(format, text as NSString, selection)
    }
  }

  // MARK: Marks around words

  private static func inline(_ mark: String, _ s: NSString, _ selection: NSRange) -> Edit {
    let n = mark.utf16.count
    let picked = s.substring(with: selection)
    if picked.contains("\n") {
      // Marks do not reach over a line break, so each line gets its own, after its list or quote mark.
      let parts = picked.components(separatedBy: "\n").map { line -> (head: String, core: String, tail: String) in
        let head = prefix(line)
        let rest = String(line.dropFirst(head.count))
        let core = rest.trimmingCharacters(in: .whitespaces)
        guard !core.isEmpty, let r = rest.range(of: core) else { return (line, "", "") }
        return (head + rest[..<r.lowerBound], core, String(rest[r.upperBound...]))
      }
      let on = parts.allSatisfy { $0.core.isEmpty || wrapped($0.core, mark) }
      let out = parts.map { p in
        p.core.isEmpty ? p.head : p.head + (on ? String(p.core.dropFirst(n).dropLast(n)) : wrapped(p.core, mark) ? p.core : mark + p.core + mark) + p.tail
      }.joined(separator: "\n")
      return Edit(range: selection, text: out, selection: NSRange(location: selection.location, length: out.utf16.count))
    }
    // Marks hug the words: spaces at the ends of the selection stay outside.
    let core = picked.trimmingCharacters(in: .whitespaces)
    let inner = core.isEmpty ? selection : NSRange(location: selection.location + (picked as NSString).range(of: core).location, length: core.utf16.count)
    if !core.isEmpty, wrapped(core, mark) {
      let bare = String(core.dropFirst(n).dropLast(n))
      return Edit(range: inner, text: bare, selection: NSRange(location: inner.location, length: bare.utf16.count))
    }
    if has(mark, before: inner.location, after: NSMaxRange(inner), in: s) {
      return Edit(range: NSRange(location: inner.location - n, length: inner.length + 2 * n), text: s.substring(with: inner),
                  selection: NSRange(location: inner.location - n, length: inner.length))
    }
    // At the closing mark of what was just typed: step past it, as pressing ⌘B again ends the bold.
    if selection.length == 0, starts(mark, at: selection.location, in: s) {
      return Edit(range: selection, text: "", selection: NSRange(location: selection.location + n, length: 0))
    }
    return Edit(range: inner, text: mark + s.substring(with: inner) + mark, selection: NSRange(location: inner.location + n, length: inner.length))
  }

  /// How many of `mark`'s character run up to `at` (backwards) or from it.
  private static func run(_ mark: String, from at: Int, step: Int, in s: NSString) -> Int {
    let c = mark.utf16.first!
    var i = step < 0 ? at - 1 : at, count = 0
    while i >= 0, i < s.length, s.character(at: i) == c { count += 1; i += step }
    return count
  }

  /// `*` and `**` share a character: one or three of them hold an italic, two or three a bold.
  private static func holds(_ mark: String, _ count: Int) -> Bool { mark == "*" ? count == 1 || count == 3 : count >= mark.utf16.count }

  private static func has(_ mark: String, before: Int, after: Int, in s: NSString) -> Bool {
    holds(mark, run(mark, from: before, step: -1, in: s)) && holds(mark, run(mark, from: after, step: 1, in: s))
  }

  private static func starts(_ mark: String, at: Int, in s: NSString) -> Bool { holds(mark, run(mark, from: at, step: 1, in: s)) }

  private static func wrapped(_ core: String, _ mark: String) -> Bool {
    let s = core as NSString, n = mark.utf16.count
    guard s.length > 2 * n else { return false }
    return holds(mark, run(mark, from: 0, step: 1, in: s)) && holds(mark, run(mark, from: s.length, step: -1, in: s))
  }

  private static func link(_ s: NSString, _ selection: NSRange) -> Edit {
    let picked = s.substring(with: selection)
    if picked.hasPrefix("http://") || picked.hasPrefix("https://") {
      return Edit(range: selection, text: "[](\(picked))", selection: NSRange(location: selection.location + 1, length: 0))
    }
    let at = selection.location + (picked.isEmpty ? 1 : picked.utf16.count + 3)
    return Edit(range: selection, text: "[\(picked)]()", selection: NSRange(location: at, length: 0))
  }

  /// ponytail: only puts a fence on; ⌘Z or deleting the marks takes it off.
  private static func codeBlock(_ s: NSString, _ selection: NSRange) -> Edit {
    let before = selection.location > 0 && s.character(at: selection.location - 1) != 10 ? "\n" : ""
    let after = NSMaxRange(selection) < s.length && s.character(at: NSMaxRange(selection)) != 10 ? "\n" : ""
    let open = before + "```\n"
    return Edit(range: selection, text: open + s.substring(with: selection) + "\n```" + after,
                selection: NSRange(location: selection.location + open.utf16.count, length: selection.length))
  }

  // MARK: Marks at the start of lines

  /// A line's indent and list or quote mark: `  - `, `2. `, `> `, else "".
  private static func prefix(_ line: String) -> String {
    line.firstMatch(of: /^\s*(?:[-*+]|\d{1,9}[.)]|>)(?:\s+|$)/).map { String($0.output) } ?? ""
  }

  private static func isKind(_ f: Format, _ line: String) -> Bool {
    switch f {
    case .bullet: line.firstMatch(of: /^\s*[-*+](?:\s|$)/) != nil
    case .ordered: line.firstMatch(of: /^\s*\d{1,9}[.)](?:\s|$)/) != nil
    default: line.firstMatch(of: /^\s*>/) != nil
    }
  }

  private static func lines(_ f: Format, _ s: NSString, _ selection: NSRange) -> Edit {
    var range = s.lineRange(for: selection)
    if range.length > 0, s.character(at: NSMaxRange(range) - 1) == 10 { range.length -= 1 }
    let old = s.substring(with: range).components(separatedBy: "\n")
    let single = old.count == 1
    let on = old.contains { isKind(f, $0) } && old.allSatisfy { isKind(f, $0) || $0.trimmingCharacters(in: .whitespaces).isEmpty }
    var n = 0
    let new = old.map { line -> String in
      if !single, line.trimmingCharacters(in: .whitespaces).isEmpty { return line }
      let indent = String(line.prefix { $0 == " " || $0 == "\t" })
      let body = String(line.dropFirst(prefix(line).isEmpty ? indent.count : prefix(line).count))
      if on { return indent + body }
      n += 1
      return indent + (f == .bullet ? "- " : f == .ordered ? "\(n). " : "> ") + body
    }.joined(separator: "\n")
    guard selection.length == 0 else { return Edit(range: range, text: new, selection: NSRange(location: range.location, length: new.utf16.count)) }
    // The caret keeps its place in the words.
    let fromEnd = NSMaxRange(range) - selection.location
    return Edit(range: range, text: new, selection: NSRange(location: range.location + max(0, new.utf16.count - fromEnd), length: 0))
  }

  /// A line break inside a list or a quote: the next line opens with the same mark, and on an item left empty the mark goes
  /// instead. nil where a plain line break is right.
  /// ponytail: numbers below an item put in the middle are not counted again.
  public static func newline(in text: String, selection: NSRange) -> Edit? {
    let s = text as NSString
    var range = s.lineRange(for: NSRange(location: selection.location, length: 0))
    if range.length > 0, s.character(at: NSMaxRange(range) - 1) == 10 { range.length -= 1 }
    let line = s.substring(with: range), mark = prefix(line)
    guard !mark.isEmpty, NSMaxRange(selection) <= NSMaxRange(range), selection.location >= range.location + mark.utf16.count,
      !inFence(s.substring(to: range.location)) else { return nil }
    if line.trimmingCharacters(in: .whitespaces) == mark.trimmingCharacters(in: .whitespaces) {
      return Edit(range: range, text: "", selection: NSRange(location: range.location, length: 0))
    }
    var next = mark
    if let m = mark.firstMatch(of: /\d+/), let number = Int(m.output) { next.replaceSubrange(m.range, with: String(number + 1)) }
    return Edit(range: selection, text: "\n" + next, selection: NSRange(location: selection.location + 1 + next.utf16.count, length: 0))
  }

  /// Tab / Shift+Tab on list items: one level in or out. nil when a line is not a list item.
  public static func indent(in text: String, selection: NSRange, out: Bool) -> Edit? {
    let s = text as NSString
    var range = s.lineRange(for: selection)
    if range.length > 0, s.character(at: NSMaxRange(range) - 1) == 10 { range.length -= 1 }
    let old = s.substring(with: range).components(separatedBy: "\n")
    guard old.allSatisfy({ isKind(.bullet, $0) || isKind(.ordered, $0) }) else { return nil }
    let new = old.map { out ? String($0.dropFirst(min(2, $0.prefix { $0 == " " }.count))) : "  " + $0 }.joined(separator: "\n")
    guard selection.length == 0 else { return Edit(range: range, text: new, selection: NSRange(location: range.location, length: new.utf16.count)) }
    let fromEnd = NSMaxRange(range) - selection.location
    return Edit(range: range, text: new, selection: NSRange(location: range.location + max(0, new.utf16.count - fromEnd), length: 0))
  }

  /// `above` leaves a code fence open.
  public static func inFence(_ above: String) -> Bool {
    above.components(separatedBy: "\n").filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") }.count % 2 == 1
  }

  // MARK: How it looks while typed

  public enum Style: Equatable, Sendable {
    case bold, italic, strike, code, codeBlock, link, quote
    /// The marks themselves, quieter than the words.
    case mark
    /// A list mark's `-`, `*` or `+`, drawn as •.
    case bullet
    /// A list item or quote line; its wrapped lines hang under the words after `prefix`.
    case item(prefix: Int)
  }

  public struct Span: Equatable, Sendable {
    public let range: NSRange
    public let style: Style
    public init(range: NSRange, style: Style) { self.range = range; self.style = style }
  }

  private static func regex(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
  private static let codeSpan = regex("(`+)(?!`)(.+?)(?<!`)\\1(?!`)")
  private static let linkSpan = regex("\\[([^\\]\\n]*)\\]\\(([^)\\s]*)\\)")
  private static let emphasis: [(NSRegularExpression, Int, [Style])] = [
    (regex("(?<!\\*)\\*\\*\\*(?=[^\\s*])(.+?)(?<=[^\\s*])\\*\\*\\*(?!\\*)"), 3, [.bold, .italic]),
    (regex("(?<!\\*)\\*\\*(?=[^\\s*])(.+?)(?<=[^\\s*])\\*\\*(?!\\*)"), 2, [.bold]),
    (regex("(?<!\\*)\\*(?=[^\\s*])([^*]+?)(?<=[^\\s*])\\*(?!\\*)"), 1, [.italic]),
    (regex("~~(?=\\S)(.+?)(?<=\\S)~~"), 2, [.strike]),
  ]

  /// The styles of a request's Markdown, outer first. A subset, as `MarkdownPreview` draws it: no nesting inside code.
  public static func spans(_ text: String) -> [Span] {
    let s = text as NSString
    var out: [Span] = [], fenced = false, at = 0
    while at < s.length {
      let whole = s.lineRange(for: NSRange(location: at, length: 0))
      at = NSMaxRange(whole)
      let line = s.substring(with: whole).trimmingCharacters(in: .newlines)
      let range = NSRange(location: whole.location, length: line.utf16.count)
      if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
        fenced.toggle()
        out += [Span(range: range, style: .codeBlock), Span(range: range, style: .mark)]
        continue
      }
      if fenced { out.append(Span(range: range, style: .codeBlock)); continue }

      let mark = prefix(line)
      if !mark.isEmpty {
        let sign = NSRange(location: range.location + mark.prefix { $0.isWhitespace }.utf16.count, length: mark.trimmingCharacters(in: .whitespaces).utf16.count)
        if isKind(.quote, line) { out.append(Span(range: range, style: .quote)) }
        out += [Span(range: range, style: .item(prefix: mark.utf16.count)), Span(range: sign, style: isKind(.bullet, line) ? .bullet : .mark)]
      }
      var taken: [NSRange] = []
      func free(_ r: NSRange) -> Bool { !taken.contains { NSIntersectionRange($0, r).length > 0 } }
      func marks(_ r: NSRange, _ n: Int) -> [Span] {
        [Span(range: NSRange(location: r.location, length: n), style: .mark), Span(range: NSRange(location: NSMaxRange(r) - n, length: n), style: .mark)]
      }
      let body = NSRange(location: range.location + mark.utf16.count, length: range.length - mark.utf16.count)
      for m in codeSpan.matches(in: text, range: body) {
        taken.append(m.range)
        out.append(Span(range: m.range, style: .code)); out += marks(m.range, m.range(at: 1).length)
      }
      for m in linkSpan.matches(in: text, range: body) where free(m.range) {
        // Only the address is out of bounds for emphasis; the words can be bold.
        let label = m.range(at: 1)
        let tail = NSRange(location: NSMaxRange(label), length: NSMaxRange(m.range) - NSMaxRange(label))
        taken.append(tail)
        out += [Span(range: label, style: .link), Span(range: NSRange(location: m.range.location, length: 1), style: .mark), Span(range: tail, style: .mark)]
      }
      for (r, n, styles) in emphasis {
        for m in r.matches(in: text, range: body) {
          let ends = marks(m.range, n)
          guard ends.allSatisfy({ free($0.range) }) else { continue }
          out += styles.map { Span(range: m.range(at: 1), style: $0) } + ends
        }
      }
    }
    return out
  }
}
