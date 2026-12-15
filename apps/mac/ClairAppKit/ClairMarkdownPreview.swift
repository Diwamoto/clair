#if os(macOS)
  import ClairShared
  import AppKit
  import ClairDesignSystem
  import ClairEditorCore
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color

  /// E15: native Markdown preview of the active file's buffer (unsaved edits included). No WebView or JS
  /// (spec §4, §12); ```mermaid fences are drawn natively by `MermaidView`: blocks come from `MarkdownPreview.parse`, inline markup from `AttributedString(markdown:)`.
  struct MarkdownPreviewPane: View {
    let buffers: EditorBuffers
    let root: String?
    let path: String?
    /// Body text size; headings and code scale with it.
    var fontSize: Double = 13
    /// The pane it is shown in, for ⌘F (`PaneFind`); nil elsewhere.
    var pane: Int? = nil

    var body: some View {
      if let root, let path, MarkdownPreview.isMarkdown(path), case .ready(let m)? = buffers.peek(path) {
        let _ = buffers.edits[path]  // observed: re-render on every edit, not only on save
        // ponytail: reparses the whole buffer per keystroke on the main actor; debounce off-main if big docs lag.
        let blocks = MarkdownPreview.parse(m.buffer.snapshot.string())
        let entry = pane.flatMap { PaneFind.shared.open[$0] }
        let query = entry?.query ?? ""
        let counts = query.isEmpty ? [] : blocks.map { MarkdownBlockView.matches(query, in: $0.block) }
        let total = counts.reduce(0, +)
        // The selected match as (block, text within it, occurrence within that text).
        let current: (block: Int, seg: Int, k: Int)? = entry.flatMap { PaneFind.current($0, total: total) }.map { g in
          var g = g, i = 0, seg = 0
          while g >= counts[i] { g -= counts[i]; i += 1 }
          for text in MarkdownBlockView.texts(of: blocks[i].block) {
            let n = PaneFind.ranges(of: query, in: text).count
            if g < n { break }
            g -= n; seg += 1
          }
          return (i, seg, g)
        }
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
              ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                MarkdownBlockView(block: b.block, root: root, path: path, scale: fontSize / 13,
                                  find: query, current: current.flatMap { $0.block == i ? ($0.seg, $0.k) : nil }).id(i)
              }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .background(C.canvas)
          .textSelection(.enabled)
          .onChange(of: buffers.topLine[path]) { _, line in
            if let line, let i = MarkdownPreview.block(at: line, in: blocks) { proxy.scrollTo(i, anchor: .top) }
          }
          .onChange(of: current?.block) { _, i in if let i { proxy.scrollTo(i, anchor: .center) } }
          .overlay(alignment: .topTrailing) { if let pane { PreviewFindBar(pane: pane, total: total) } }
        }
        // Only web/mail links leave the app, in the default browser; relative and custom-scheme links do nothing.
        .environment(\.openURL, OpenURLAction { url in
          if ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(url) }
          return .handled
        })
        .environment(\.colorScheme, .dark)  // dark only for now (owner, 2026-12-06)
      } else {
        Text(tr("Markdown ファイルを開くとプレビューを表示します。"))
          .font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
          .frame(maxWidth: .infinity, maxHeight: .infinity).background(C.canvas)
      }
    }
  }

  struct MarkdownBlockView: View {
    let block: MarkdownBlock
    let root: String
    let path: String
    let scale: Double
    /// Body text colour: the preview's quieter `textSecondary`; chat replies read in `textPrimary` (canvas `ChatTurn`).
    var ink: Color = C.textSecondary
    /// ⌘F: every occurrence is marked; `current` (text `seg` of `texts(of:)`, its `k`th occurrence) is the selected one.
    var find = ""
    var current: (seg: Int, k: Int)? = nil

    var body: some View {
      switch block {
      case .heading(let level, let text):
        inline(text, size: [26, 21, 17, 15, 13, 12][level - 1]).font(.system(size: [26, 21, 17, 15, 13, 12][level - 1] * scale, weight: .semibold))
          .foregroundStyle(C.textPrimary).padding(.top, level <= 2 ? 8 : 4)
        if level <= 2 { Rectangle().fill(C.divider).frame(height: 1) }
      case .paragraph(let text):
        inline(text).font(.system(size: 13 * scale)).foregroundStyle(ink)
      case .listItem(let marker, let depth, let text, let checked):
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          if let checked { Image(systemName: checked ? "checkmark.square" : "square").foregroundStyle(C.textTertiary) }
          else { Text(marker).foregroundStyle(C.textTertiary) }
          inline(text)
        }
        .font(.system(size: 13 * scale)).foregroundStyle(ink).padding(.leading, CGFloat(depth) * 18 * scale)
      case .code(let language, let text) where language.lowercased() == "mermaid" && MermaidDiagram.parse(text) != nil:
        MermaidView(diagram: MermaidDiagram.parse(text)!)
      case .code(_, let text):
        ScrollView(.horizontal, showsIndicators: false) {
          Text(marked(AttributedString(text), seg: 0)).font(.system(size: 12 * scale, design: .monospaced)).foregroundStyle(C.code).padding(10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(C.panel, in: RoundedRectangle(cornerRadius: Radius.card))
      case .quote(let text):
        inline(text).font(.system(size: 13 * scale)).foregroundStyle(C.textTertiary)
          .padding(.leading, 12).overlay(alignment: .leading) { Rectangle().fill(C.divider).frame(width: 3) }
      case .table(let header, let rows):
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
          GridRow { ForEach(Array(header.enumerated()), id: \.offset) { inline($1, size: 12, seg: $0).fontWeight(.semibold) } }
          Divider()
          ForEach(Array(rows.enumerated()), id: \.offset) { r, row in
            let first = header.count + rows.prefix(r).reduce(0) { $0 + $1.count }
            GridRow { ForEach(Array(row.enumerated()), id: \.offset) { inline($1, size: 12, seg: first + $0) } }
          }
        }
        .font(.system(size: 12 * scale)).foregroundStyle(ink)
      case .image(let alt, let source):
        if let url = MarkdownPreview.localImage(source, root: root, file: path) {
          AsyncImage(url: url) { image in image.resizable().scaledToFit().frame(maxWidth: 640, alignment: .leading) }
            placeholder: { Text(alt).foregroundStyle(C.textMuted) }
            .accessibilityLabel(alt)
        } else {
          // Remote images are never fetched; show what they are instead.
          Label(alt.isEmpty ? source : alt, systemImage: "photo").font(.system(size: 12 * scale)).foregroundStyle(C.textMuted)
        }
      case .rule:
        Rectangle().fill(C.divider).frame(height: 1)
      }
    }

    /// `size` is the block's unscaled text size. SF Mono at the text's size reads larger than SF Pro and Hiragino
    /// beside it, so inline code takes 0.9 of it, in the code colour.
    private func inline(_ s: String, size: Double = 13, seg: Int = 0) -> Text {
      var a = Self.rendered(s)
      for run in a.runs where run.inlinePresentationIntent?.contains(.code) == true {
        a[run.range].font = .system(size: size * 0.9 * scale, design: .monospaced)
        a[run.range].foregroundColor = C.code
      }
      return Text(marked(a, seg: seg))
    }

    private static func rendered(_ s: String) -> AttributedString {
      (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }

    /// The texts ⌘F searches, in the order the block draws them (`seg`): what is shown, not the Markdown source.
    static func texts(of block: MarkdownBlock) -> [String] {
      switch block {
      case .heading(_, let t), .paragraph(let t), .listItem(_, _, let t, _), .quote(let t): [String(rendered(t).characters)]
      case .code(let language, let text): language.lowercased() == "mermaid" && MermaidDiagram.parse(text) != nil ? [] : [text]
      case .table(let header, let rows): (header + rows.flatMap { $0 }).map { String(rendered($0).characters) }
      case .image, .rule: []
      }
    }

    static func matches(_ query: String, in block: MarkdownBlock) -> Int {
      texts(of: block).reduce(0) { $0 + PaneFind.ranges(of: query, in: $1).count }
    }

    /// Marks ⌘F's occurrences in text `seg` of the block; the selected one is drawn solid.
    private func marked(_ a: AttributedString, seg: Int) -> AttributedString {
      guard !find.isEmpty else { return a }
      var a = a
      for (k, r) in PaneFind.ranges(of: find, in: String(a.characters)).enumerated() {
        guard let range = Range(r, in: a) else { continue }
        if let current, current.seg == seg, current.k == k {
          a[range].backgroundColor = Color(nsColor: .findHighlightColor)
          a[range].foregroundColor = .black
        } else {
          a[range].backgroundColor = Color(nsColor: .findHighlightColor).opacity(0.35)
        }
      }
      return a
    }
  }
#endif

#if os(macOS)
  /// CSV / TSV opened in the preview pane as an editable grid. Each committed cell (Return or focus
  /// leaving it) rewrites the buffer as one undo unit, so ⌘Z, dirty and ⌘S work as in the text editor.
  /// Cells draw as plain `Text`; only the selected one is a live `TextField`. A field per cell meant
  /// an NSTextField per visible cell, which made a 6 000-row file crawl on every scroll.
  struct TablePane: View {
    let buffers: EditorBuffers
    let path: String
    let onEdit: (String) -> Void
    /// The pane it is shown in, for ⌘F (`PaneFind`); nil elsewhere.
    var pane: Int? = nil
    @State private var rows: [[String]] = []
    @State private var cell: Cell?
    @FocusState private var editing: Cell?
    @State private var grab = false  // focus the field only when the user picked the cell, not when it scrolls back in
    @State private var dirty = false  // a cell move fires commit up to three times; only a real edit pays for the 1 MB re-serialize
    private struct Cell: Hashable { let r: Int, c: Int }

    var body: some View {
      if case .ready(let m)? = buffers.peek(path), let sep = TableFile.separator(path) {
        let edit = buffers.edits[path, default: 0]
        let width = width(rows)
        let found = matches, marked = Set(found)
        let current = pane.flatMap { PaneFind.shared.open[$0] }.flatMap { PaneFind.current($0, total: found.count) }
        VStack(spacing: 0) {
          ScrollViewReader { proxy in
          ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
              Section {
                ForEach(rows.indices, id: \.self) { r in
                  HStack(spacing: 0) {
                    gutter("\(r + 1)", width: 40, active: cell?.r == r).contextMenu {
                      Button(tr("上に行を挿入")) { mutate(m, sep) { $0.insert(Array(repeating: "", count: width), at: r) } }
                      Button(tr("下に行を挿入")) { mutate(m, sep) { $0.insert(Array(repeating: "", count: width), at: r + 1) } }
                      Button(tr("行を削除")) { mutate(m, sep) { $0.remove(at: r) } }
                    }
                    ForEach(0..<width, id: \.self) { c in cellView(m, sep, r, c, found: marked.contains(Cell(r: r, c: c))).id(Cell(r: r, c: c)) }
                  }
                }
              } header: {
                HStack(spacing: 0) {
                  gutter("", width: 40, active: false)
                  ForEach(0..<width, id: \.self) { c in
                    gutter(TableFile.columnName(c), width: Self.colWidth, active: cell?.c == c).contextMenu {
                      Button(tr("左に列を挿入")) { mutate(m, sep) { rs in for i in rs.indices { rs[i].insert("", at: min(c, rs[i].count)) } } }
                      Button(tr("右に列を挿入")) { mutate(m, sep) { rs in for i in rs.indices { rs[i].insert("", at: min(c + 1, rs[i].count)) } } }
                      Button(tr("列を削除")) { mutate(m, sep) { rs in for i in rs.indices where c < rs[i].count { rs[i].remove(at: c) } } }
                    }
                  }
                }
              }
            }
          }
          .overlay(alignment: .topTrailing) { if let pane { PreviewFindBar(pane: pane, total: found.count) } }
          // The selected match becomes the selected cell (without taking focus from the find field).
          .onChange(of: current.map { found[$0] }) { _, at in
            guard let at else { return }
            cell = at
            proxy.scrollTo(at.r)  // materialise the lazy row, then bring its cell into view
            DispatchQueue.main.async { proxy.scrollTo(at, anchor: .center) }
          }
          }
          Divider()
          HStack(spacing: 12) {
            Text(cell.map { "\(TableFile.columnName($0.c))\($0.r + 1)" } ?? "—").monospacedDigit().foregroundStyle(C.textSecondary)
            Text(tr("%@ 行 × %@ 列", rows.count, width)).foregroundStyle(C.textTertiary)
            Spacer()
            Button(tr("行を追加")) { mutate(m, sep) { $0.append(Array(repeating: "", count: width)) } }
            Button(tr("列を追加")) { mutate(m, sep) { rs in for i in rs.indices { rs[i].append("") } } }
          }
          .buttonStyle(.borderless).font(Typography.font(Typography.chrome)).padding(.horizontal, 10).padding(.vertical, 4).background(C.chrome)
        }
        .defaultScrollAnchor(.topLeading)
        .background(C.canvas)
        .onAppear { reload(m, sep) }
        .onChange(of: edit) { _, _ in if editing == nil { reload(m, sep) } }  // outside edits land when no cell is being typed in
        .onChange(of: cell) { old, _ in if old != nil { commit(m, sep) } }
        .onChange(of: editing) { _, now in if now == nil { commit(m, sep) } }  // focus left the pane or the row scrolled away
      } else {
        Text(tr("CSV / TSV ファイルを開くと表で編集できます。"))
          .font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
          .frame(maxWidth: .infinity, maxHeight: .infinity).background(C.canvas)
      }
    }

    private static let colWidth: CGFloat = 120
    private func width(_ rows: [[String]]) -> Int { max(rows.map(\.count).max() ?? 0, 1) }

    /// Row/column header cell: grey band like a spreadsheet, highlighted on the selected row/column.
    private func gutter(_ label: String, width: CGFloat, active: Bool) -> some View {
      Text(label).font(Typography.font(active ? Typography.chromeStrong : Typography.chrome).monospacedDigit())
        .foregroundStyle(active ? C.debugBlueText : C.textTertiary)
        .frame(width: width, height: RowHeight.compact).background(active ? C.surfaceActive : C.chrome)
        .overlay(alignment: .trailing) { C.divider.frame(width: 0.5) }
        .overlay(alignment: .bottom) { C.divider.frame(height: 0.5) }
    }

    /// ⌘F's matching cells, row by row. ponytail: rescans every cell per render while a search is open; index if big files lag.
    private var matches: [Cell] {
      guard let query = pane.flatMap({ PaneFind.shared.open[$0]?.query }), !query.isEmpty else { return [] }
      return rows.enumerated().flatMap { r, row in
        row.enumerated().compactMap { c, v in PaneFind.ranges(of: query, in: v).isEmpty ? nil : Cell(r: r, c: c) }
      }
    }

    private func cellView(_ m: EditorTransactionManager, _ sep: Character, _ r: Int, _ c: Int, found: Bool = false) -> some View {
      let selected = cell == Cell(r: r, c: c)
      let value = binding(r, c)
      let numeric = r > 0 && Double(value.wrappedValue.trimmingCharacters(in: .whitespaces)) != nil
      let font = Typography.font(r == 0 ? Typography.chromeStrong : Typography.chrome).monospacedDigit()
      return Group {
        if selected {
          TextField("", text: value)
            .textFieldStyle(.plain).font(font).multilineTextAlignment(numeric ? .trailing : .leading)
            .focused($editing, equals: Cell(r: r, c: c))
            .onAppear { if grab { grab = false; editing = Cell(r: r, c: c) } }
            .onSubmit { commit(m, sep); if r + 1 < rows.count { select(r + 1, c) } }  // Return moves down, as in Excel
            .onKeyPress(.tab, phases: .down) { key in  // the only field, so Tab no longer walks cells by itself
              let i = r * width(rows) + c + (key.modifiers.contains(.shift) ? -1 : 1)
              guard i >= 0, i < rows.count * width(rows) else { return .ignored }
              select(i / width(rows), i % width(rows)); return .handled
            }
        } else {
          Text(value.wrappedValue).font(font).lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: numeric ? .trailing : .leading)
            .contentShape(Rectangle()).onTapGesture { select(r, c) }  // not a Button: that is an NSView per cell again
            .accessibilityAddTraits(.isButton).accessibilityAction { select(r, c) }
        }
      }
        .padding(.horizontal, 6).frame(width: Self.colWidth, height: RowHeight.compact)
        .background(found ? Color(nsColor: .findHighlightColor).opacity(0.35) : r == 0 ? C.surfaceActive : r % 2 == 0 ? C.surfaceHover : C.canvas)
        .overlay(alignment: .trailing) { C.divider.opacity(0.6).frame(width: 0.5) }
        .overlay(alignment: .bottom) { C.divider.opacity(0.6).frame(height: 0.5) }
        .overlay { if selected { Rectangle().stroke(C.debugBlue, lineWidth: 2) } }
    }

    private func select(_ r: Int, _ c: Int) { cell = Cell(r: r, c: c); grab = true }

    private func binding(_ r: Int, _ c: Int) -> Binding<String> {
      Binding(get: { r < rows.count && c < rows[r].count ? rows[r][c] : "" }, set: { v in
        guard r < rows.count else { return }
        while rows[r].count <= c { rows[r].append("") }  // ragged rows grow only when typed into
        rows[r][c] = v; dirty = true
      })
    }

    private func reload(_ m: EditorTransactionManager, _ sep: Character) {
      rows = TableFile.parse(m.buffer.snapshot.string(), separator: sep); dirty = false
    }

    private func mutate(_ m: EditorTransactionManager, _ sep: Character, _ f: (inout [[String]]) -> Void) {
      f(&rows); dirty = true; commit(m, sep)
    }

    private func commit(_ m: EditorTransactionManager, _ sep: Character) {
      guard dirty else { return }
      dirty = false
      let snap = m.buffer.snapshot, old = snap.string()
      let text = TableFile.serialize(rows, separator: sep, lineEnding: old.contains("\r\n") ? "\r\n" : "\n",
                                     trailingNewline: old.isEmpty || old.hasSuffix("\n"))
      // Re-serializing an untouched file may still normalize quoting; only a real cell change writes.
      guard rows != TableFile.parse(old, separator: sep) else { return }
      guard (try? m.apply([TextEdit(range: snap.fullRange, replacement: text)], label: tr("表の編集"))) != nil else { return }
      buffers.refresh(path); buffers.edited(path); onEdit(path)
    }
  }
#endif
