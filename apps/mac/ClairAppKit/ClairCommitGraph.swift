#if os(macOS)
  import ClairShared
  import ClairDesignSystem
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color

  /// V17: branch/merge history as a lane graph; the selected commit opens in a side view on the right, every file's diff
  /// stacked in one scroll. The graph keeps its place on the left.
  /// Pages of `pageSize` commits load off the main actor as the list scrolls to its end.
  struct CommitGraphPane: View {
    let root: String
    @State private var graph = CommitGraph()
    @State private var loading = false
    @State private var exhausted = false
    @State private var selected: String?
    @State private var files: [(path: String, model: DiffView.Model)] = []
    @State private var loadingFiles = false
    @AppStorage("clair.diffSplit") private var split = false
    @AppStorage("clair.commitGraphWidth") private var graphWidth = 520.0

    nonisolated static let pageSize = 400
    private static let laneWidth: CGFloat = 12
    private static let rowHeight: CGFloat = RowHeight.control
    private static let lanePalette: [Color] = [C.debugBlue, C.codeString, C.codeKeyword, C.codeType, C.codeFunc, C.codeNumber, C.danger]

    var body: some View {
      if !FileManager.default.fileExists(atPath: root + "/.git") {
        Text(tr("Git リポジトリではありません。")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
          .frame(maxWidth: .infinity, maxHeight: .infinity).background(C.canvas)
      } else {
        GeometryReader { geo in
          HStack(spacing: 0) {
            if let selected {
              // The diff side keeps at least 320 pt; the graph at least 240.
              list.frame(width: max(240, min(graphWidth, geo.size.width - 320)))
                .overlay(alignment: .trailing) {
                  Rectangle().fill(DesignTokens.Line.hairline).frame(width: 1)
                    .overlay { SplitHandle(horizontal: true, ratio: graphWidth, total: 1, onRatio: { graphWidth = min(max($0, 240), 1400) }).frame(width: 6) }
                }
              detailView(selected)
            } else {
              list
            }
          }
        }
        .background(C.canvas)
        .task(id: root) {
          graph = CommitGraph(); exhausted = false; selected = nil; files = []
          await loadMore()
        }
      }
    }

    private var list: some View {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(Array(graph.rows.enumerated()), id: \.offset) { i, row in
            rowView(row)
              .onAppear { if i == graph.rows.count - 1 { Task { await loadMore() } } }
          }
          if loading { ProgressView().controlSize(.small).padding(8) }
          if graph.rows.isEmpty, exhausted { Text(tr("コミットがありません")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary).padding(12) }
        }.clairScroller()
      }
    }

    private func rowView(_ row: GraphRow) -> some View {
      let c = row.commit
      let on = c.id == selected
      return Button { open(c.id) } label: {
        HStack(spacing: 10) {
          lanes(row).frame(width: CGFloat(row.width) * Self.laneWidth, height: Self.rowHeight)
          Text(c.id.prefix(8)).font(Typography.font(Typography.chrome, family: .mono)).foregroundStyle(C.textMuted)
          ForEach(c.refs, id: \.self) { ref in
            Text(ref).font(Typography.font(Typography.chromeStrong)).lineLimit(1)
              .foregroundStyle(ref.hasPrefix("tag: ") ? C.codeType : C.textPrimary)
              .padding(.horizontal, 6).padding(.vertical, 2)
              .background(C.surfaceActive, in: RoundedRectangle(cornerRadius: Radius.control))
          }
          Text(c.subject).font(Typography.font(c.isHead ? Typography.chromeStrong : Typography.chrome)).lineLimit(1)
            .foregroundStyle(on ? C.textPrimary : C.textSecondary)
          Spacer(minLength: 8)
          Text("\(c.author) · \(c.date)").font(Typography.font(Typography.chrome)).lineLimit(1).foregroundStyle(C.textMuted)
        }
        .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: Self.rowHeight, maxHeight: Self.rowHeight)
        .background(on ? C.surfaceActive : .clear)
      }
      .help(c.subject)
      .buttonStyle(HoverWashStyle(radius: 0))
      .accessibilityElement(children: .combine)
    }

    private func lanes(_ row: GraphRow) -> some View {
      let palette = Self.lanePalette
      return Canvas { ctx, size in
        let w = Self.laneWidth, h = size.height, mid = h / 2
        func x(_ lane: Int) -> CGFloat { CGFloat(lane) * w + w / 2 }
        func color(_ lane: Int) -> Color { palette[lane % palette.count] }
        func line(_ from: CGPoint, _ to: CGPoint, _ lane: Int) {
          var p = Path()
          p.move(to: from)
          if from.x == to.x { p.addLine(to: to) } else { p.addCurve(to: to, control1: CGPoint(x: from.x, y: (from.y + to.y) / 2), control2: CGPoint(x: to.x, y: (from.y + to.y) / 2)) }
          ctx.stroke(p, with: .color(color(lane)), lineWidth: 1.5)
        }
        let node = CGPoint(x: x(row.lane), y: mid)
        for l in row.passing { line(CGPoint(x: x(l), y: 0), CGPoint(x: x(l), y: h), l) }
        for l in row.converging { line(CGPoint(x: x(l), y: 0), node, l) }
        for l in row.parents { line(node, CGPoint(x: x(l), y: h), l) }
        let r: CGFloat = row.commit.isHead ? 4.5 : 3.5
        ctx.fill(Path(ellipseIn: CGRect(x: node.x - r, y: mid - r, width: r * 2, height: r * 2)), with: .color(color(row.lane)))
        if row.commit.isHead {
          ctx.stroke(Path(ellipseIn: CGRect(x: node.x - r - 2, y: mid - r - 2, width: r * 2 + 4, height: r * 2 + 4)), with: .color(C.textPrimary), lineWidth: 1)
        }
      }
    }

    private func detailView(_ id: String) -> some View {
      let subject = graph.rows.first { $0.commit.id == id }?.commit.subject ?? ""
      // The commit's subject and close button stay fixed above the scrolling diffs.
      return VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .top) {
          Text(subject).font(Typography.font(Typography.title)).foregroundStyle(C.textPrimary)
            .lineLimit(3).help(subject).textSelection(.enabled)
          Spacer(minLength: 8)
          Button { selected = nil } label: { Image(systemName: "xmark") }
            .accessibilityLabel(tr("閉じる")).help(tr("閉じる"))
            .foregroundStyle(C.textSecondary).buttonStyle(.hoverWash)
        }
        .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 10)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
          if loadingFiles {
            ProgressView().frame(maxWidth: .infinity).padding(24)
          } else if files.isEmpty {
            Text(tr("差分はありません。")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary).frame(maxWidth: .infinity).padding(24)
          }
          // Every file of the commit stacked; each DiffView gets its full height (19px rows) so only the outer
          // view scrolls vertically, and each file's header stays pinned until the next one pushes it off.
          ForEach(Array(files.enumerated()), id: \.offset) { _, f in
            Section {
              DiffView(
                target: DiffTarget(path: f.path, staged: false, untracked: false), model: f.model,
                threads: [:], suggestions: [], onComment: { _, _, _ in }, onSuggest: { _, _ in },
                onResolve: { _ in }, onApply: { _ in nil }, onReject: { _ in }, onSend: nil,
                onClose: { selected = nil }, editor: nil, onSave: nil, isDirty: false,
                label: String(id.prefix(8)), commentable: false, showsHeader: false)
              .frame(height: 19 * CGFloat(max(f.model.rows.count, 1)) + 24)
            } header: { fileHeader(f.path, f.model) }
          }
        }.clairScroller()
      }
      }
    }

    private func fileHeader(_ path: String, _ m: DiffView.Model) -> some View {
      HStack {
        Text(path).font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary)
        Text("+\(m.added)").font(Typography.font(Typography.chrome)).foregroundStyle(C.success)
        Text("−\(m.removed)").font(Typography.font(Typography.chrome)).foregroundStyle(C.danger)
        Spacer()
        Button { split.toggle() } label: { Image(systemName: split ? "rectangle" : "rectangle.split.2x1") }
          .accessibilityLabel(split ? tr("インライン") : tr("並べて表示"))
          .foregroundStyle(C.textSecondary).buttonStyle(.hoverWash)
          .help(split ? tr("差分を 1 列で表示") : tr("変更前と変更後を左右に並べて表示"))
      }
      .padding(.horizontal, 16).frame(height: RowHeight.control).background(C.canvas)
      .overlay(alignment: .bottom) { Rectangle().fill(DesignTokens.Line.hairline).frame(height: 1) }
    }

    private func loadMore() async {
      guard !loading, !exhausted else { return }
      loading = true
      let root = root, skip = graph.rows.count
      let page = await Task.detached(priority: .userInitiated) { CommitGraph.page(root, skip: skip, count: Self.pageSize) }.value
      loading = false
      guard root == self.root, skip == graph.rows.count else { return }
      graph.append(page)
      exhausted = page.count < Self.pageSize
    }

    private func open(_ id: String) {
      selected = id
      files = []; loadingFiles = true
      let root = root
      Task {
        let loaded = await Task.detached(priority: .userInitiated) {
          CommitGraph.files(root, id).map { (path: $0.path, model: DiffView.model($0.patch, path: $0.path)) }
        }.value
        guard selected == id else { return }
        files = loaded; loadingFiles = false
      }
    }
  }
#endif
