import ClairEditorCore
import ClairEditorView
import SwiftTreeSitter

/// E11: maps a tree-sitter capture name (`@keyword`, `@string.special`, ...)
/// onto the coarse `EditorTokenKind` the renderer knows how to paint.
/// Unrecognized captures — punctuation, delimiters, `@spell`, anything a
/// vendored query names that this switch doesn't list — fall back to
/// `.plain`, never throw. Matched on the capture's first dotted component
/// only (`nameComponents.first`), since e.g. `string.special.key` should
/// still resolve as a string.
///
/// ponytail: coarse first-component matching, not the full capture
/// hierarchy (e.g. `@keyword.return` and `@keyword.function` both just
/// become `.keyword`). `EditorTokenKind` only has 10 cases; a richer palette
/// would need `EditorTokenKind` itself to grow first.
enum CaptureMapping {
  static func kind(for nameComponents: [String], in language: EditorLanguageID? = nil) -> EditorTokenKind {
    guard let first = nameComponents.first else { return .plain }
    // Atom One Dark's json.less paints true/false/null cyan, not constant orange.
    if language == .json || language == .jsonc, first == "constant" { return .special }
    // HCL attribute names and object keys: `variable.*` is One Dark red.
    if language == .terraform, nameComponents == ["variable", "member"] { return .tag }
    // YAML / TOML mapping keys: One Dark paints them red, like JSON keys.
    if language == .yaml || language == .toml, first == "property" { return .tag }
    // tree-sitter-sql: CASE/WHEN, TEMPORARY, UNIQUE/CASCADE are keywords too.
    if language == .sql, ["conditional", "storageclass"].contains(first) || nameComponents == ["type", "qualifier"] {
      return .keyword
    }
    switch first {
    case "keyword": return .keyword
    // JSON object keys, Markdown headings/markers, JSX tags: One Dark red.
    case "string" where nameComponents.last == "key": return .tag
    // `constant.character.escape` / `string.regexp`: One Dark cyan.
    case "string" where nameComponents.contains { ["escape", "regex", "regexp"].contains($0) }: return .special
    case "escape": return .special
    case "tag": return .tag
    case "text":
      switch nameComponents.dropFirst().first {
      case "title": return .tag
      case "literal": return .string
      case "uri", "reference": return .function
      default: return .plain
      }
    case "string", "character": return .string
    case "comment": return .comment
    // One Dark `constant.*` (booleans, nil, ALL_CAPS names) is orange like numbers.
    case "number", "float", "boolean", "constant": return .number
    // Classes and `Foo(...)` constructors: One Dark `entity.name.class` yellow.
    case "type", "constructor": return .type
    case "function", "method": return .function
    case "variable", "parameter", "property", "field", "attribute": return .variable
    default: return .plain
    }
  }
}

/// Owns one file's `SyntaxParser` + compiled query and turns a parse tree
/// into `[EditorHighlightSpan]`. One instance per open file, on the actor
/// that also owns that file's parser (see `ClairAppKit`'s per-file
/// highlight task) — not `Sendable`, same as `SyntaxParser` itself.
public final class SyntaxHighlighter {
  public let languageID: EditorLanguageID
  private let parser: SyntaxParser
  private let query: Query?
  /// E13: foldable ranges of the last parse — one per header line (the
  /// widest multi-line syntax node starting on it), sorted by start.
  public private(set) var foldRanges: [TextUTF8Range] = []
  /// Bracket pair colorization of the last parse; paint after the syntax spans so it wins.
  public private(set) var bracketSpans: [EditorHighlightSpan] = []

  public init(languageID: EditorLanguageID) throws {
    self.languageID = languageID
    let grammar = languageID.grammar
    self.parser = try SyntaxParser(language: grammar.language)
    self.query = grammar.query
  }

  /// Full parse + highlight, for a freshly opened file or whenever `update`
  /// falls back to it. `INV-PERF-005`: cancellable by the caller wrapping
  /// this in a `Task` it can cancel; a mid-flight cancellation just discards
  /// the result, `parser`'s own state is left exactly as it was before.
  public func reset(to snapshot: TextSnapshot) throws -> [EditorHighlightSpan] {
    let tree = try parser.reset(to: snapshot)
    foldRanges = Self.folds(tree: tree, languageID: languageID)
    bracketSpans = Self.brackets(tree: tree)
    return Self.spans(tree: tree, query: query, languageID: languageID, snapshot: snapshot)
  }

  /// Incremental reparse (`SyntaxParser.update`, this type never reparses
  /// from scratch itself) plus a fresh highlight pass over the resulting
  /// tree. tree-sitter has no incremental *query* API in this binding, so
  /// re-running the query over the (incrementally reparsed) tree is what
  /// keeps this fast: `SyntaxParser.lastReadByteCount` after this call is
  /// still the cheap incremental number: BUDGET-OP-100 measured 4.13 ms for
  /// a 4 MiB JSON single-character edit.
  public func update(
    edits: [TextEdit], oldSnapshot: TextSnapshot, newSnapshot: TextSnapshot
  ) throws -> [EditorHighlightSpan] {
    let tree = try parser.update(edits: edits, oldSnapshot: oldSnapshot, newSnapshot: newSnapshot)
    foldRanges = Self.folds(tree: tree, languageID: languageID)
    bracketSpans = Self.brackets(tree: tree)
    return Self.spans(tree: tree, query: query, languageID: languageID, snapshot: newSnapshot)
  }

  /// Walks every named node once (same order of cost as the highlight query pass).
  static func folds(tree: Tree, languageID: EditorLanguageID) -> [TextUTF8Range] {
    guard let root = tree.rootNode else { return [] }
    var widest: [UInt32: (start: UInt32, end: UInt32)] = [:]
    // `node.parent` walks from the root in tree-sitter, so the root is excluded by position instead.
    func visit(_ node: Node, root: Bool) {
      let rows = node.pointRange
      let foldable = node.nodeType.map { Self.isFoldable($0, languageID: languageID) } ?? false
      if !root, node.isNamed, foldable, rows.upperBound.row > rows.lowerBound.row {
        let bytes = node.byteRange
        let row = rows.lowerBound.row
        if widest[row].map({ bytes.upperBound > $0.end }) ?? true {
          widest[row] = (min(bytes.lowerBound, widest[row]?.start ?? .max), bytes.upperBound)
        }
      }
      node.enumerateChildren { visit($0, root: false) }
    }
    visit(root, root: true)
    return widest.values.sorted { $0.start < $1.start }
      .map { TextUTF8Range(UTF8Offset(Int($0.start)), UTF8Offset(Int($0.end))) }
  }

  /// Bracket pair colorization (VS Code's): paired bracket tokens coloured by nesting depth, the
  /// rest `.unmatchedBracket`. Only anonymous grammar tokens count, so a bracket inside a string or
  /// comment (one token) stays uncoloured; zero-width tokens are tree-sitter's MISSING recovery nodes.
  /// ponytail: re-walks the whole tree per parse like `folds`; limit to changed ranges if 10 MiB edits lag.
  static func brackets(tree: Tree) -> [EditorHighlightSpan] {
    guard let root = tree.rootNode else { return [] }
    let closers: [String: String] = ["(": ")", "[": "]", "{": "}", "${": "}", "#{": "}", "$(": ")"]
    var spans: [EditorHighlightSpan] = []
    var open: [(closer: String, span: Int)] = []
    func visit(_ node: Node) {
      let bytes = node.byteRange
      if !node.isNamed, bytes.upperBound > bytes.lowerBound, let type = node.nodeType {
        let range = TextUTF8Range(UTF8Offset(Int(bytes.lowerBound)), UTF8Offset(Int(bytes.upperBound)))
        if let closer = closers[type] {
          open.append((closer, spans.count))
          spans.append(EditorHighlightSpan(range: range, kind: .bracket(depth: open.count - 1)))
        } else if [")", "]", "}"].contains(type) {
          if open.last?.closer == type {
            open.removeLast()
            spans.append(EditorHighlightSpan(range: range, kind: .bracket(depth: open.count)))
          } else {
            spans.append(EditorHighlightSpan(range: range, kind: .unmatchedBracket))
          }
        }
      }
      node.enumerateChildren { visit($0) }
    }
    visit(root)
    for unclosed in open {
      spans[unclosed.span] = EditorHighlightSpan(range: spans[unclosed.span].range, kind: .unmatchedBracket)
    }
    return spans
  }

  /// Only structural containers earn a gutter marker. A multiline expression,
  /// argument list, string, or comment is not a useful fold by itself.
  private static func isFoldable(_ type: String, languageID: EditorLanguageID) -> Bool {
    switch languageID {
    case .markdown: return ["section", "fenced_code_block"].contains(type)
    case .swift:
      return ["class_declaration", "struct_declaration", "enum_declaration", "protocol_declaration",
              "extension_declaration", "function_declaration", "init_declaration", "deinit_declaration",
              "if_statement", "for_statement", "while_statement", "switch_statement", "do_statement",
              "guard_statement", "lambda_literal"].contains(type)
    case .python:
      return ["class_definition", "function_definition", "if_statement", "for_statement",
              "while_statement", "try_statement", "with_statement", "match_statement"].contains(type)
    case .ruby:
      return ["class", "module", "method", "singleton_method", "if", "unless", "case",
              "case_match", "while", "until", "for", "do_block", "begin_block", "lambda"].contains(type)
    case .go:
      return ["function_declaration", "method_declaration", "type_declaration", "if_statement",
              "for_statement", "expression_switch_statement", "type_switch_statement", "select_statement"].contains(type)
    case .javascript, .typescript:
      return ["class_declaration", "function_declaration", "generator_function_declaration",
              "method_definition", "arrow_function", "function_expression", "if_statement",
              "for_statement", "for_in_statement", "while_statement", "do_statement",
              "switch_statement", "try_statement", "interface_declaration", "enum_declaration"].contains(type)
    case .json, .jsonc: return ["object", "array"].contains(type)
    case .rust:
      return ["function_item", "struct_item", "enum_item", "impl_item", "trait_item", "mod_item",
              "if_expression", "for_expression", "while_expression", "loop_expression", "match_expression"].contains(type)
    case .bash, .sh, .dotenv:
      return ["function_definition", "if_statement", "for_statement", "while_statement",
              "case_statement", "c_style_for_statement"].contains(type)
    case .java:
      return ["class_declaration", "interface_declaration", "enum_declaration", "record_declaration",
              "method_declaration", "constructor_declaration", "if_statement", "for_statement",
              "enhanced_for_statement", "while_statement", "do_statement", "switch_expression",
              "switch_statement", "try_statement"].contains(type)
    case .php:
      return ["class_declaration", "interface_declaration", "enum_declaration", "function_definition",
              "method_declaration", "namespace_definition", "if_statement", "for_statement",
              "foreach_statement", "while_statement", "do_statement", "switch_statement", "try_statement"].contains(type)
    case .terraform: return ["block", "object", "for_object_expr", "for_tuple_expr"].contains(type)
    case .html: return ["element", "script_element", "style_element"].contains(type)
    case .yaml: return ["block_mapping_pair", "block_sequence_item", "flow_mapping", "flow_sequence"].contains(type)
    case .css: return ["block", "rule_set", "media_statement", "keyframe_block_list"].contains(type)
    case .toml: return ["table", "table_array_element", "inline_table", "array"].contains(type)
    case .c:
      return ["compound_statement", "struct_specifier", "enum_specifier", "union_specifier",
              "initializer_list", "preproc_if", "preproc_ifdef"].contains(type)
    case .sql: return ["statement", "subquery", "cte"].contains(type)
    case .csv, .tsv: return false
    // ponytail: name-pattern guess for the 2026-11-30 grammars; give one a list above if it folds badly.
    default:
      return type.hasSuffix("block") || type.hasSuffix("body") || type.hasSuffix("_list") && type.contains("declaration")
        || ["compound_statement", "element", "object", "array", "table", "section", "function_definition",
            "class_definition", "if_statement", "for_statement", "while_statement"].contains(type)
    }
  }

  private static func spans(
    tree: Tree, query: Query?, languageID: EditorLanguageID, snapshot: TextSnapshot
  ) -> [EditorHighlightSpan] {
    // No compiled query (e.g. a malformed vendored `.scm` — `EditorGrammar`
    // swallows `Query.init` failures into `nil` rather than crashing a
    // parse) means no spans, not a crash: `INV-PERF-005`'s "欠けても正しさは
    // 損なわれない" (missing highlights degrade the view, never correctness).
    if languageID == .csv || languageID == .tsv { return columnSpans(tree: tree) }
    guard let query else { return [] }
    // A node captured by several patterns keeps one pattern's capture. Most
    // vendored queries list the generic `(identifier) @variable` first and
    // specific patterns after it (nvim-treesitter: last wins); Go, Rust and
    // JSON keep upstream tree-sitter-highlight order (first wins). Within one
    // pattern the first capture stays (`@comment @spell`).
    let firstWins = [.go, .rust, .json, .jsonc].contains(languageID)
    var winners: [Range<UInt32>: (pattern: Int, kind: EditorTokenKind)] = [:]
    let cursor = query.execute(in: tree)
    while let match = cursor.next() {
      guard match.predicates.allSatisfy({ allows($0, match, snapshot) }) else { continue }
      for capture in match.captures {
        let bytes = capture.node.byteRange
        guard bytes.upperBound > bytes.lowerBound else { continue }
        if let winner = winners[bytes],
          firstWins ? winner.pattern <= match.patternIndex : winner.pattern >= match.patternIndex
        { continue }
        winners[bytes] = (match.patternIndex, CaptureMapping.kind(for: capture.nameComponents, in: languageID))
      }
    }
    // Outer nodes first so a nested capture paints over its parent.
    return winners.sorted {
      $0.key.lowerBound != $1.key.lowerBound
        ? $0.key.lowerBound < $1.key.lowerBound : $0.key.upperBound > $1.key.upperBound
    }.map {
      EditorHighlightSpan(
        range: TextUTF8Range(UTF8Offset(Int($0.key.lowerBound)), UTF8Offset(Int($0.key.upperBound))),
        kind: $0.value.kind)
    }
  }

  /// Rainbow CSV: each row's n-th field gets the n-th colour of a fixed cycle, so a column
  /// reads as one colour down the file. A walk, not a query: a query would need a pattern per column.
  static func columnSpans(tree: Tree) -> [EditorHighlightSpan] {
    let cycle: [EditorTokenKind] = [.plain, .function, .string, .keyword, .number, .type, .special, .tag]
    var spans: [EditorHighlightSpan] = []
    tree.rootNode?.enumerateChildren { row in
      guard row.nodeType == "row" else { return }
      var column = 0
      row.enumerateChildren { field in
        guard field.nodeType == "field" else { return }
        let bytes = field.byteRange
        if bytes.upperBound > bytes.lowerBound {
          spans.append(EditorHighlightSpan(
            range: TextUTF8Range(UTF8Offset(Int(bytes.lowerBound)), UTF8Offset(Int(bytes.upperBound))),
            kind: cycle[column % cycle.count]))
        }
        column += 1
      }
    }
    return spans
  }

  /// `#eq?` / `#match?` / `#any-of?` against the captured text. SwiftTreeSitter's
  /// own `QueryMatch.allowed(in:)` assumes UTF-16 input (it halves byte
  /// offsets), and this parser reads UTF-8, so the text comes from `byteRange`.
  /// ponytail: `#is-not? local` passes — no locals.scm tracking; add a scope
  /// resolver if Ruby's local-vs-method split matters.
  private static func allows(_ predicate: Predicate, _ match: QueryMatch, _ snapshot: TextSnapshot) -> Bool {
    switch predicate {
    case .set, .generic, .isNot: return true
    default:
      return predicate.captures(in: match).allSatisfy { capture in
        let bytes = capture.node.byteRange
        let range = TextUTF8Range(UTF8Offset(Int(bytes.lowerBound)), UTF8Offset(Int(bytes.upperBound)))
        return (try? snapshot.text(in: range)).map(predicate.evalulate(with:)) ?? false
      }
    }
  }
}
