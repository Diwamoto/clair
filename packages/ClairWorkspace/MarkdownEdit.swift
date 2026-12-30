import Foundation

/// Formatting in the box a request to a Mate is written in, as it will look in the thread (owner, 2026-12-30: WYSIWYG, no
/// format strip). The words stay Markdown, which is what a Mate reads and the thread draws: a key writes the marks, `spans`
/// says how to show the words, `hidden` which marks are out of sight, and `rest` / `step` / `erase` keep the caret and the
/// Delete key off those. Ranges are UTF-16, as `NSTextView` counts.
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
    if let e = leave(in: s as String, at: selection), s.substring(with: NSRange(location: selection.location, length: n)) == mark { return e }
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
    case heading(Int)
    /// The marks around words, never drawn.
    case mark
    /// The mark a quote or a heading opens with, never drawn.
    case lead
    /// A link's brackets and address, drawn only while the caret is in the link.
    case reveal
    /// A code block's fence, drawn only while the caret is on its line.
    case fence
    /// Drawn, quieter than the words: a list's number, and marks with nothing between them yet.
    case sign
    /// A list mark's `-`, `*` or `+`, drawn as •.
    case bullet
    /// A list item; its wrapped lines hang under the words after `prefix`.
    case item(prefix: Int)
  }

  public struct Span: Equatable, Sendable {
    public let range: NSRange
    public let style: Style
    /// What a `mark` or `reveal` is one end of, both ends included; else `range`.
    public let whole: NSRange
    public init(range: NSRange, style: Style, whole: NSRange? = nil) { self.range = range; self.style = style; self.whole = whole ?? range }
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
  /// The same with a space before the closing mark: not Markdown yet, but on its way there while the caret is at that mark.
  private static let typing: [(NSRegularExpression, Int, [Style])] = [
    (regex("(?<!\\*)\\*\\*\\*(?=[^\\s*])([^*]+?\\s)\\*\\*\\*(?!\\*)"), 3, [.bold, .italic]),
    (regex("(?<!\\*)\\*\\*(?=[^\\s*])([^*]+?\\s)\\*\\*(?!\\*)"), 2, [.bold]),
    (regex("(?<!\\*)\\*(?=[^\\s*])([^*]+?\\s)\\*(?!\\*)"), 1, [.italic]),
    (regex("~~(?=\\S)([^~]+?\\s)~~"), 2, [.strike]),
  ]

  /// The styles of a request's Markdown, outer first. A subset, as `MarkdownPreview` draws it: no nesting inside code.
  public static func spans(_ text: String, caret: Int? = nil) -> [Span] {
    let s = text as NSString
    var out: [Span] = [], fenced = false, at = 0
    while at < s.length {
      let whole = s.lineRange(for: NSRange(location: at, length: 0))
      at = NSMaxRange(whole)
      let line = s.substring(with: whole).trimmingCharacters(in: .newlines)
      let range = NSRange(location: whole.location, length: line.utf16.count)
      if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
        fenced.toggle()
        out += [Span(range: range, style: .codeBlock), Span(range: range, style: .fence)]
        continue
      }
      if fenced { out.append(Span(range: range, style: .codeBlock)); continue }

      let mark = prefix(line)
      if !mark.isEmpty {
        let sign = NSRange(location: range.location + mark.prefix { $0.isWhitespace }.utf16.count, length: mark.trimmingCharacters(in: .whitespaces).utf16.count)
        let quote = isKind(.quote, line)
        out += quote
          ? [Span(range: range, style: .quote), Span(range: NSRange(location: range.location, length: mark.utf16.count), style: .lead)]
          : [Span(range: range, style: .item(prefix: mark.utf16.count)), Span(range: sign, style: isKind(.bullet, line) ? .bullet : .sign)]
      }
      let head = line.firstMatch(of: /^(#{1,6}) +/).map { (level: $0.1.count, length: $0.0.utf16.count) }
      if let head {
        out += [Span(range: range, style: .heading(head.level)), Span(range: NSRange(location: range.location, length: head.length), style: .lead)]
      }
      var taken: [NSRange] = []
      func free(_ r: NSRange) -> Bool { !taken.contains { NSIntersectionRange($0, r).length > 0 } }
      func marks(_ r: NSRange, _ n: Int) -> [Span] {
        [r.location, NSMaxRange(r) - n].map { Span(range: NSRange(location: $0, length: n), style: .mark, whole: r) }
      }
      let lead = head?.length ?? mark.utf16.count, body = NSRange(location: range.location + lead, length: range.length - lead)
      for m in codeSpan.matches(in: text, range: body) {
        taken.append(m.range)
        out.append(Span(range: m.range, style: .code)); out += marks(m.range, m.range(at: 1).length)
      }
      for m in linkSpan.matches(in: text, range: body) where free(m.range) {
        // Only the address is out of bounds for emphasis; the words can be bold.
        let label = m.range(at: 1)
        let tail = NSRange(location: NSMaxRange(label), length: NSMaxRange(m.range) - NSMaxRange(label))
        taken.append(tail)
        // Without words there would be nothing left to see.
        let ends: Style = label.length == 0 ? .sign : .reveal
        out += [Span(range: label, style: .link), Span(range: NSRange(location: m.range.location, length: 1), style: ends, whole: m.range), Span(range: tail, style: ends, whole: m.range)]
      }
      if let caret, let empty = emptyPair(s, at: caret), NSIntersectionRange(empty, body) == empty, free(empty) { out.append(Span(range: empty, style: .sign)) }
      let open = caret.map { at in typing.map { ($0.0, $0.1, $0.2, Optional(at)) } } ?? []
      for (r, n, styles, at) in emphasis.map({ ($0.0, $0.1, $0.2, Int?.none) }) + open {
        for m in r.matches(in: text, range: body) where at == nil || NSMaxRange(m.range) - n == at {
          let ends = marks(m.range, n)
          guard ends.allSatisfy({ free($0.range) }) else { continue }
          out += styles.map { Span(range: m.range(at: 1), style: $0) } + ends
        }
      }
    }
    return out
  }

  // MARK: Marks out of sight

  /// Marks not drawn, next to each other as one, and on which sides of them the caret stands. Both sides look the same. At a
  /// closing mark both are kept: inside goes on in bold, one → is out of it. At an opening one it is always outside, at the
  /// start of a line always after the mark.
  struct Hidden: Equatable { var range: NSRange; var before: Bool, after: Bool }

  static func hidden(_ text: String, selection: NSRange) -> [Hidden] {
    var out: [Hidden] = []
    for m in spans(text, caret: selection.length == 0 ? selection.location : nil).sorted(by: { $0.range.location < $1.range.location }) {
      let from = m.whole.location, to = NSMaxRange(m.whole)
      switch m.style {
      case .mark, .lead: break
      case .reveal: if selection.location > from, NSMaxRange(selection) < to { continue }
      case .fence: if selection.location >= from, NSMaxRange(selection) <= to { continue }
      default: continue
      }
      let h = Hidden(range: m.range, before: m.style != .lead, after: m.style == .lead || m.style == .fence || m.range.location != from)
      if let last = out.last, NSMaxRange(last.range) == h.range.location {
        let lead = last.after && !last.before
        out[out.count - 1] = Hidden(range: NSUnionRange(last.range, h.range), before: last.before, after: lead || last.after || h.after)
      } else { out.append(h) }
    }
    return out
  }

  /// What `restyle` leaves out.
  public static func hiddenRanges(_ text: String, selection: NSRange) -> [NSRange] { hidden(text, selection: selection).map(\.range) }

  /// Where a caret moved to `new` comes to stand, so that it is never in the middle of marks out of sight: on the side it
  /// comes from.
  public static func rest(in text: String, from old: Int, to new: Int) -> Int {
    guard let h = hidden(text, selection: NSRange(location: new, length: 0)).first(where: { $0.range.location <= new && new <= NSMaxRange($0.range) }) else { return new }
    let a = h.range.location, b = NSMaxRange(h.range)
    if !h.before { return b }
    if !h.after || new == a { return a }
    return old < a || old == b && new < b ? a : b
  }

  /// → and ← over marks out of sight; nil where nothing is in the way.
  public static func step(in text: String, at: Int, forward: Bool) -> Int? {
    let s = text as NSString
    guard let h = hidden(text, selection: NSRange(location: at, length: 0)).first(where: { at == (forward ? $0.range.location : NSMaxRange($0.range)) }) else { return nil }
    let a = h.range.location, b = NSMaxRange(h.range)
    if h.before, h.after { return forward ? b : a }
    if forward { return b < s.length ? NSMaxRange(s.rangeOfComposedCharacterSequence(at: b)) : b }
    return a > 0 ? s.rangeOfComposedCharacterSequence(at: a - 1).location : b
  }

  private struct Pair { let whole: NSRange, inner: NSRange, ends: [NSRange] }

  private static func covers(_ r: NSRange, _ q: NSRange) -> Bool { r.location <= q.location && NSMaxRange(r) >= NSMaxRange(q) }

  /// The words between marks, the innermost first.
  private static func pairs(_ text: String, caret: Int? = nil) -> [Pair] {
    let ends = Dictionary(grouping: spans(text, caret: caret).filter { $0.style == .mark || $0.style == .reveal }, by: \.whole)
    return ends.compactMap { whole, e -> Pair? in
      let e = e.map(\.range).sorted { $0.location < $1.location }
      guard e.count == 2 else { return nil }
      return Pair(whole: whole, inner: NSRange(location: NSMaxRange(e[0]), length: e[1].location - NSMaxRange(e[0])), ends: e)
    }.sorted { $0.whole.length < $1.whole.length }
  }

  /// A selection as it looks: all the words between two marks are those words, and with more around them the marks belong too.
  public static func settled(in text: String, selection: NSRange) -> NSRange {
    guard selection.length > 0 else { return selection }
    let all = pairs(text)
    var r = selection
    for p in all where covers(r, p.inner) && !covers(p.whole, r) { r = NSUnionRange(r, p.whole) }
    for p in all.reversed() where covers(r, p.inner) && covers(p.whole, r) { r = p.inner }
    return r
  }

  /// `**|**`, just written by ⌘B.
  private static func emptyPair(_ s: NSString, at: Int) -> NSRange? {
    for mark in ["*", "~~", "`"] {
      let n = run(mark, from: at, step: -1, in: s)
      if n > 0, n <= 3, n % mark.utf16.count == 0, n == run(mark, from: at, step: 1, in: s) { return NSRange(location: at - n, length: 2 * n) }
    }
    return nil
  }

  /// Delete (or fn+Delete) where marks are out of sight: it takes what is seen and leaves no half of a pair. nil: nothing
  /// special, AppKit's own does it.
  /// ponytail: typing or ⌘B over a selection that cuts through one mark of a pair leaves the other in sight.
  public static func erase(in text: String, selection: NSRange, forward: Bool = false) -> Edit? {
    let s = text as NSString, at = selection.location
    if selection.length > 0 {
      var r = settled(in: text, selection: selection)
      let all = pairs(text)
      for p in all where covers(r, p.inner) { r = NSUnionRange(r, p.whole) }
      let cut = all.filter { !covers(r, $0.whole) }.flatMap(\.ends).filter { NSIntersectionRange($0, r).length > 0 }.sorted { $0.location < $1.location }
      for c in cut { r = NSUnionRange(r, c) }
      return r == selection && cut.isEmpty ? nil : Edit(range: r, text: cut.map(s.substring).joined(), selection: NSRange(location: r.location, length: 0))
    }
    let look = spans(text, caret: at)
    func leadEnd(_ from: Int) -> NSRange? {
      look.lazy.compactMap { span -> NSRange? in
        switch span.style {
        case .item(let n) where span.range.location == from: NSRange(location: from, length: n)
        case .lead where span.range.location == from: span.range
        default: nil
        }
      }.first
    }
    if forward {
      // The next line joins this one without the mark it opened with.
      if at < s.length, s.character(at: at) == 10, let next = leadEnd(at + 1) {
        return Edit(range: NSRange(location: at, length: 1 + next.length), text: "", selection: selection)
      }
    } else {
      if let empty = emptyPair(s, at: at), look.contains(where: { $0.style == .sign && $0.range == empty }) {
        return Edit(range: empty, text: "", selection: NSRange(location: empty.location, length: 0))
      }
      let line = s.lineRange(for: NSRange(location: at, length: 0)).location
      if let lead = leadEnd(line), NSMaxRange(lead) == at {
        if s.substring(with: lead).hasPrefix(" "), let e = indent(in: text, selection: selection, out: true) { return e }
        return Edit(range: lead, text: "", selection: NSRange(location: line, length: 0))
      }
    }
    guard let h = hidden(text, selection: selection).first(where: { forward ? $0.range.location <= at && at < NSMaxRange($0.range) : $0.range.location < at && at <= NSMaxRange($0.range) })
    else { return nil }
    let a = h.range.location, b = NSMaxRange(h.range)
    guard forward ? b < s.length : a > 0 else { return Edit(range: NSRange(location: at, length: 0), text: "", selection: selection) }
    let gone = s.rangeOfComposedCharacterSequence(at: forward ? b : a - 1)
    return Edit(range: gone, text: "", selection: NSRange(location: gone.location, length: 0))
  }

  /// Leaving `**words |**`: the spaces go after the mark, or it would not count as one. nil when there are none.
  public static func leave(in text: String, at selection: NSRange) -> Edit? {
    guard selection.length == 0, let p = pairs(text, caret: selection.location).first(where: { $0.ends[1].location == selection.location }) else { return nil }
    let s = text as NSString, words = s.substring(with: p.inner), spaces = String(words.reversed().prefix { $0 == " " || $0 == "\u{3000}" }.reversed())
    guard !spaces.isEmpty, spaces != words, s.character(at: p.ends[1].location) != 96 else { return nil }
    let range = NSRange(location: p.ends[1].location - spaces.utf16.count, length: spaces.utf16.count + p.ends[1].length)
    return Edit(range: range, text: s.substring(with: p.ends[1]) + spaces, selection: NSRange(location: NSMaxRange(range), length: 0))
  }
}
