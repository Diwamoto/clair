#if os(macOS)
  import AppKit

  /// Rich text on the pasteboard as the Markdown it was drawn from (owner, 2026-12-25). A copy from a rendered page or from
  /// a Mate's reply holds its headings, lists, bold and links only in the HTML or RTF; the plain string beside them has none.
  enum MarkdownPaste {
    /// nil when the plain string is the right paste: nothing to mark, copied code, or a conversion that would lose words.
    static func markdown(_ pb: NSPasteboard) -> String? {
      let plain = pb.string(forType: .string)
      let made: String?
      // Editors put their code's colors and bold into the RTF; where there is HTML too, its tags say what is meant.
      if let html = pb.string(forType: .html) { made = HTML.markdown(html) } else { made = pb.data(forType: .rtf).flatMap(rtf) }
      guard let made, plain.map({ keeps($0, in: made) }) ?? true else { return nil }
      return made
    }

    /// Every word and line of the plain string is still there, in order.
    static func keeps(_ plain: String, in made: String) -> Bool {
      func words(_ s: String) -> [Character] { s.filter { !$0.isWhitespace && !"•◦▪‣⁃".contains($0) } }
      func lines(_ s: String) -> Int { s.split(whereSeparator: \.isNewline).filter { !$0.allSatisfy(\.isWhitespace) }.count }
      var rest = words(made)[...]
      for c in words(plain) {
        guard let i = rest.firstIndex(of: c) else { return false }
        rest = rest[(i + 1)...]
      }
      return lines(made) >= lines(plain)
    }

    /// Marks hug the words and do not reach over a line break.
    fileprivate static func wrap(_ mark: String, _ s: String) -> String {
      s.components(separatedBy: "\n").map { line in
        let core = line.trimmingCharacters(in: .whitespaces)
        guard !core.isEmpty, let r = line.range(of: core) else { return line }
        return line[..<r.lowerBound] + mark + core + mark + line[r.upperBound...]
      }.joined(separator: "\n")
    }

    fileprivate static func code(_ s: String) -> String {
      s.contains("`") ? "`` " + s + " ``" : wrap("`", s)
    }

    fileprivate static func link(_ label: String, _ href: String?) -> String? {
      guard let href, let scheme = URL(string: href)?.scheme?.lowercased(), ["http", "https", "mailto"].contains(scheme),
        !label.contains("\n"), !label.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
      if label == href || label + "/" == href { return href }
      return "[\(label)](\(href.replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29").replacingOccurrences(of: " ", with: "%20")))"
    }

    // MARK: RTF

    /// What SwiftUI's selectable text (a Mate's reply), Notes and TextEdit copy. Fonts and links only: RTF has no headings.
    private static func rtf(_ data: Data) -> String? {
      guard data.count <= 1_000_000, let text = NSAttributedString(rtf: data, documentAttributes: nil) else { return nil }
      // Code in a font this Mac lacks reads back as Helvetica, and its keywords as bold words.
      let source = String(decoding: data, as: UTF8.self)
      for m in source.matches(of: /\\f\d+\\f\w+(?:\\\w+)* ?([^;\\{}]+);/) {
        let name = String(m.output.1)
        if name.contains(/(?i)mono|menlo|courier|monaco|consol|code/), !name.hasPrefix("."), NSFont(name: name, size: 12) == nil { return nil }
      }
      struct Look: Equatable { var bold = false, italic = false, strike = false, code = false, link: String? }
      let s = text.string as NSString
      var runs: [(range: NSRange, look: Look)] = []
      text.enumerateAttributes(in: NSRange(location: 0, length: s.length)) { a, r, _ in
        let traits = (a[.font] as? NSFont)?.fontDescriptor.symbolicTraits ?? []
        var look = Look(link: (a[.link] as? URL)?.absoluteString ?? a[.link] as? String)
        look.code = traits.contains(.monoSpace); look.bold = traits.contains(.bold); look.italic = traits.contains(.italic)
        look.strike = (a[.strikethroughStyle] as? Int ?? 0) != 0
        if let last = runs.last, last.look == look { runs[runs.count - 1].range.length += r.length } else { runs.append((r, look)) }
      }
      let worded = runs.filter { !s.substring(with: $0.range).allSatisfy(\.isWhitespace) }
      // Code over more than one line is a copy from an editor or a terminal, comments in another font or not.
      if worded.contains(where: { $0.look.code && s.substring(with: $0.range).trimmingCharacters(in: .newlines).contains("\n") }) { return nil }
      // A look all the words share is the source's own style, not emphasis.
      let allBold = worded.allSatisfy(\.look.bold), allItalic = worded.allSatisfy(\.look.italic), allCode = worded.allSatisfy(\.look.code)
      if allCode { return nil }

      var out = "", marked = false, counts: [Int: Int] = [:]
      s.enumerateSubstrings(in: NSRange(location: 0, length: s.length), options: .byParagraphs) { _, line, whole, _ in
        var from = line.location
        let depth = line.length > 0 ? (text.attribute(.paragraphStyle, at: line.location, effectiveRange: nil) as? NSParagraphStyle)?.textLists ?? [] : []
        if let list = depth.last {
          if let m = s.substring(with: line).firstMatch(of: /^\t[^\t]*\t/) { from += m.output.utf16.count }
          counts = counts.filter { $0.key <= depth.count }
          let n = counts[depth.count, default: 0] + 1
          counts[depth.count] = n
          out += String(repeating: "  ", count: depth.count - 1) + (list.isOrdered ? "\(n). " : "- "); marked = true
        } else { counts = [:] }
        for run in runs {
          let r = NSIntersectionRange(run.range, NSRange(location: from, length: NSMaxRange(line) - from))
          guard r.length > 0 else { continue }
          var words = s.substring(with: r).replacingOccurrences(of: "\u{2028}", with: "\n")
          let bare = words
          if run.look.code { words = code(words) } else {
            if run.look.strike { words = wrap("~~", words) }
            if run.look.italic, !allItalic { words = wrap("*", words) }
            if run.look.bold, !allBold { words = wrap("**", words) }
          }
          if let l = link(words, run.look.link) { words = l; marked = true }
          if words != bare { marked = true }
          out += words
        }
        if NSMaxRange(whole) > NSMaxRange(line) { out += "\n" }
      }
      return marked ? out : nil
    }

    // MARK: HTML

    /// What browsers, Slack and Electron apps copy. Read as a tree, never drawn: `NSAttributedString(html:)` would run
    /// WebKit and fetch the page's pictures.
    /// ponytail: pictures become their alt text, and bold said only in CSS (Google Docs) is not seen.
    private struct HTML {
      private static let blockTags: Set = [
        "address", "article", "aside", "blockquote", "center", "dd", "details", "div", "dl", "dt", "figcaption", "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5",
        "h6", "header", "hr", "li", "main", "nav", "ol", "p", "pre", "section", "summary", "table", "ul",
      ]
      private struct Unfit: Error {}
      /// `tight`: a line of its own rather than a paragraph.
      private struct Block { var text: String, tight = false, list = false }

      private var marked = false
      /// Words in code and words in all: a copy that is code through and through stays as it is.
      private var coded = 0, total = 0

      static func markdown(_ html: String) -> String? {
        // Tidy recurses: tens of thousands of nested tags overflow the stack.
        guard html.utf8.count <= 1_000_000, html.utf8.count(where: { $0 == UInt8(ascii: "<") }) <= 10_000,
          let doc = try? XMLDocument(xmlString: html, options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever]),
          let body = doc.rootElement()?.children?.first(where: { $0.name == "body" }) else { return nil }
        // An editor's or a terminal's lines, colored: the spaces count, and a link there is only an underlined URL.
        for case let e as XMLElement in body.children ?? [] where style(e).contains(/white-space:\s*pre\s*(?:;|$)/) { return nil }
        var it = HTML()
        guard let out = try? join(it.blocks(body.children ?? [], [], 0)).trimmingCharacters(in: .newlines), it.marked, it.coded < it.total else { return nil }
        return out
      }

      private static func style(_ e: XMLElement) -> String { e.attribute(forName: "style")?.stringValue?.lowercased() ?? "" }
      private static func size(_ s: String) -> Int { s.count { !$0.isWhitespace } }
      private static func holdsBlock(_ n: XMLNode, _ depth: Int = 0) -> Bool {
        depth < 200 && (n.children ?? []).contains { blockTags.contains($0.name ?? "") || holdsBlock($0, depth + 1) }
      }

      private static func join(_ blocks: [Block]) -> String {
        var out = ""
        for (i, b) in blocks.enumerated() {
          if i > 0 { out += b.tight && blocks[i - 1].tight ? "\n" : "\n\n" }
          out += b.text
        }
        return out
      }

      private mutating func blocks(_ nodes: [XMLNode], _ on: Set<String>, _ depth: Int) throws -> [Block] {
        guard depth < 200 else { throw Unfit() }
        var out: [Block] = [], line = ""
        func flush() {
          let text = line.replacing(/[ ]*\n[ ]*/, with: "\n").trimmingCharacters(in: .whitespaces)
          // `<div><br></div>` is an empty line.
          if !text.isEmpty { out.append(Block(text: text.hasSuffix("\n") ? String(text.dropLast()) : text, tight: true)) }
          line = ""
        }
        for n in nodes {
          let name = n.name ?? "", kids = n.children ?? []
          guard let e = n as? XMLElement, Self.blockTags.contains(name) || (name != "a" && Self.holdsBlock(e)) else {
            line += try inline(n, on, depth + 1)
            continue
          }
          flush()
          switch name {
          case "h1", "h2", "h3", "h4", "h5", "h6":
            let text = try inline(kids, on.union(["**"]), depth + 1).replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
            if !text.isEmpty { out.append(Block(text: String(repeating: "#", count: Int(name.dropFirst())!) + " " + text)); marked = true }
          case "p":
            out += [Block(text: Self.join(try blocks(kids, on, depth + 1)))].filter { !$0.text.isEmpty }
          case "blockquote":
            let text = Self.join(try blocks(kids, on, depth + 1))
            if !text.isEmpty { out.append(Block(text: text.components(separatedBy: "\n").map { $0.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n"))); marked = true }
          case "pre":
            let text = Self.raw(e).trimmingCharacters(in: .newlines)
            coded += Self.size(text); total += Self.size(text)
            let kind = kids.lazy.compactMap { ($0 as? XMLElement)?.attribute(forName: "class")?.stringValue?.firstMatch(of: /language-([\w+#-]+)/) }.first.map { String($0.output.1) } ?? ""
            var fence = "```"
            while text.contains(fence) { fence += "`" }
            if !text.isEmpty { out.append(Block(text: fence + kind + "\n" + text + "\n" + fence)); marked = true }
          case "hr": out.append(Block(text: "---"))
          case "ul", "ol": out += [Block(text: try list(e, on, depth + 1), list: true)].filter { !$0.text.isEmpty }
          case "table": out.append(Block(text: try table(e, on, depth + 1)))
          default: out += try blocks(kids, on, depth + 1)
          }
        }
        flush()
        return out
      }

      private mutating func list(_ e: XMLElement, _ on: Set<String>, _ depth: Int) throws -> String {
        var n = Int(e.attribute(forName: "start")?.stringValue ?? "") ?? 1, out: [String] = []
        for item in e.children ?? [] {
          let inside = try blocks(item.name == "li" ? item.children ?? [] : [item], on, depth + 1)
          guard let first = inside.first else { continue }
          // A list put straight into a list (tidy wraps it in an item of its own) belongs to the item above.
          let bare = first.list && !out.isEmpty
          let mark = e.name == "ol" ? "\(bare ? n - 1 : n). " : "- "
          var text = first.text
          for (a, b) in zip(inside, inside.dropFirst()) { text += (b.list || (a.tight && b.tight) ? "\n" : "\n\n") + b.text }
          let pad = String(repeating: " ", count: mark.count)
          let lines = text.components(separatedBy: "\n").map { $0.isEmpty ? "" : pad + $0 }.joined(separator: "\n")
          out.append(bare ? lines : mark + lines.dropFirst(pad.count))
          if !bare { n += 1 }
          marked = true
        }
        return out.joined(separator: "\n")
      }

      private mutating func table(_ e: XMLElement, _ on: Set<String>, _ depth: Int) throws -> String {
        var rows: [[String]] = [], head = false
        for part in e.children ?? [] {
          for row in part.name == "tr" ? [part] : part.children ?? [] where row.name == "tr" {
            let cells = (row.children ?? []).filter { $0.name == "th" || $0.name == "td" }
            if rows.isEmpty { head = !cells.isEmpty && cells.allSatisfy { $0.name == "th" } }
            rows.append(try cells.map {
              try inline($0.children ?? [], on, depth + 1).replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "|", with: "\\|")
            })
          }
        }
        // Without a header row it is a spreadsheet's cells, a diff or a page's layout: the plain string says it better.
        guard head, let first = rows.first else { throw Unfit() }
        rows.insert(first.map { _ in "---" }, at: 1)
        marked = true
        return rows.map { "| " + $0.joined(separator: " | ") + " |" }.joined(separator: "\n")
      }

      private mutating func inline(_ nodes: [XMLNode], _ on: Set<String>, _ depth: Int) throws -> String {
        var out = ""
        for n in nodes { out += try inline(n, on, depth) }
        return out
      }

      /// `on`: the marks already around these words.
      private mutating func inline(_ n: XMLNode, _ on: Set<String>, _ depth: Int) throws -> String {
        guard depth < 200 else { throw Unfit() }
        if n.kind == .text {
          let text = (n.stringValue ?? "").replacing(/[ \t\r\n]+/, with: " ").replacingOccurrences(of: "\u{a0}", with: " ")
          total += Self.size(text)
          return text
        }
        guard let e = n as? XMLElement else { return "" }
        let kids = e.children ?? []
        func mark(_ m: String, _ it: inout HTML) throws -> String {
          // Google Docs puts a whole copy in `<b style="font-weight:normal">`.
          if on.contains(m) || m == "**" && Self.style(e).contains(/font-weight:\s*(?:normal|400)/) { return try it.inline(kids, on, depth + 1) }
          let inside = try it.inline(kids, on.union([m]), depth + 1), text = MarkdownPaste.wrap(m, inside)
          if text != inside { it.marked = true }
          return text
        }
        switch e.name ?? "" {
        case "br": return "\n"
        case "strong", "b": return try mark("**", &self)
        case "em", "i": return try mark("*", &self)
        case "s", "del", "strike": return try mark("~~", &self)
        case "code", "tt", "samp":
          let text = Self.raw(e)
          coded += Self.size(text); total += Self.size(text)
          if !text.isEmpty { marked = true }
          return MarkdownPaste.code(text)
        case "a":
          let label = try inline(kids, on, depth + 1)
          guard let l = MarkdownPaste.link(label, e.attribute(forName: "href")?.stringValue) else { return label }
          marked = true
          return l
        case "img": return e.attribute(forName: "alt")?.stringValue ?? ""
        case "input":
          guard e.attribute(forName: "type")?.stringValue == "checkbox" else { return "" }
          marked = true
          return e.attribute(forName: "checked") == nil ? "[ ]" : "[x]"
        case "script", "style", "title", "template": return ""
        default: return try inline(kids, on, depth + 1)
        }
      }

      /// Code's words with their spaces and line breaks.
      private static func raw(_ n: XMLNode, _ depth: Int = 0) -> String {
        if n.kind == .text { return n.stringValue ?? "" }
        if n.name == "br" { return "\n" }
        return depth < 200 ? (n.children ?? []).map { raw($0, depth + 1) }.joined() : n.stringValue ?? ""
      }
    }
  }
#endif
