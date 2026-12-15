#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairShared
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line

  /// ADR-0033 / HTMLTools artboard: 標準 + マイツール. A click opens the tool in a pane of its own; dropping `.html`
  /// files anywhere on the panel copies them into `~/.clair/tools` (same name overwrites).
  struct HTMLToolsSidebar: View {
    static let mode = "chevron.left.forwardslash.chevron.right"
    /// The focused pane's tool path, lit in the list.
    let current: String?
    let open: (String) -> Void
    let gallery: () -> Void
    let add: ([String]) -> Void
    let menus: ClairMenuController
    // ponytail: re-read on appear and after this panel's own actions; a `clair tool add` while it is shown lands on the next appear.
    @State private var tools: [HTMLTools.Tool] = []
    @State private var dropping = false

    var body: some View {
      VStack(spacing: 0) {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            let mine = tools.filter { !$0.builtin }
            SidebarPanelHead(icon: "hammer", title: tr("HTML ツール"), badge: tools.count) {
              Button(action: gallery) {
                Image(systemName: "square.grid.2x2").foregroundStyle(C.textSecondary).frame(width: RowHeight.compact, height: RowHeight.compact)
              }.buttonStyle(HoverWashStyle(radius: Radius.pill)).help(tr("一覧を開く")).accessibilityLabel(tr("一覧を開く"))
            }
            SidebarHeading(tr("標準"), count: tools.count - mine.count)
            ForEach(tools.filter(\.builtin), id: \.path) { row($0) }
            SidebarHeading(tr("マイツール"), count: mine.count)
            ForEach(mine, id: \.path) { row($0) }
            if mine.isEmpty {
              SidebarState(icon: "square.and.arrow.down", title: tr("マイツールはまだありません"), detail: tr("生成した HTML をここへドロップすると追加されます"))
            }
          }.padding(.bottom, 8)
        }.clairScroller()
        Text(tr(".html をドロップして追加")).font(SidebarStyle.detail).foregroundStyle(C.textMuted)
          .frame(maxWidth: .infinity).frame(height: 44)
          .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(L.strong, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
          .sidebarFoot()
      }
      .frame(maxHeight: .infinity)
      .contentShape(Rectangle())
      .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(dropping ? L.ring : .clear, lineWidth: 1).padding(4))
      .dropDestination(for: URL.self) { urls, _ in
        let paths = urls.filter(\.isFileURL).map(\.path).filter(HTMLTools.isHTML)
        guard !paths.isEmpty else { return false }
        add(paths)
        reload()
        return true
      } isTargeted: { dropping = $0 }
      .onAppear(perform: reload)
    }

    private func reload() { tools = HTMLTools.list() }

    /// A tool's right-click menu, on its sidebar row and its gallery card.
    static func menu(_ tool: HTMLTools.Tool, open: @escaping (String) -> Void, removed: @escaping () -> Void) -> ClairMenuSpec {
      ClairMenuSpec(title: tool.name, sub: tool.builtin ? tr("Clair に同梱") : tool.path, entries: tool.builtin
        ? [.item(tr("開く")) { open(tool.path) }]
        : [
          .item(tr("開く")) { open(tool.path) },
          .item(tr("Finder で表示")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: tool.path)]) },
          .separator,
          .item(tr("ゴミ箱に入れる")) {
            try? FileManager.default.trashItem(at: URL(fileURLWithPath: tool.path), resultingItemURL: nil)
            removed()
          },
        ])
    }

    private func row(_ tool: HTMLTools.Tool) -> some View {
      let on = current == tool.path
      return SidebarRow(selected: on, action: { open(tool.path) }) {
        Image(systemName: Self.mode).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary).frame(width: 16)
        Text(tool.name).font(Typography.font(on ? Typography.sidebarStrong : Typography.sidebar))
          .foregroundStyle(on ? C.textPrimary : C.textSecondary).lineLimit(1).truncationMode(.middle)
        Spacer(minLength: 0)
      } trailing: { hovered in
        if hovered && !tool.builtin {
          Button {
            try? FileManager.default.trashItem(at: URL(fileURLWithPath: tool.path), resultingItemURL: nil)
            reload()
          } label: {
            Image(systemName: "xmark").font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textTertiary).frame(width: 18, height: 18)
          }.buttonStyle(.hoverWash).help(tr("ゴミ箱に入れる")).accessibilityLabel(tr("ゴミ箱に入れる"))
        }
      }
      .help(tool.path)
      .clairContextMenu(menus) { Self.menu(tool, open: open, removed: reload) }
    }
  }

  /// The `tools:` tab (HTMLToolsGallery artboard): every tool as a card with a live, non-interactive preview, filtered
  /// by file name. A click opens the tool like its sidebar row; dropping `.html` adds it like the panel.
  struct HTMLToolsGallery: View {
    let open: (String) -> Void
    let add: ([String]) -> Void
    let menus: ClairMenuController
    // ponytail: re-read on appear and after this tab's own actions, like the panel.
    @State private var tools: [HTMLTools.Tool] = []
    @State private var query = ""
    @State private var dropping = false

    var body: some View {
      let shown = query.isEmpty ? tools : tools.filter { $0.name.localizedCaseInsensitiveContains(query) }
      VStack(spacing: 0) {
        HStack(spacing: 8) {
          Text(tr("HTML ツール")).font(Typography.font(Typography.title)).foregroundStyle(C.textPrimary).fixedSize()
          Text(tr("%@ 件", shown.count)).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted).fixedSize()
          Spacer(minLength: 0)
          HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
            TextField(tr("ツールを検索"), text: $query).textFieldStyle(.plain)
              .font(Typography.font(Typography.chrome)).foregroundStyle(C.textPrimary)
              .accessibilityLabel(tr("ツールを検索"))
          }
          .padding(.horizontal, 8).frame(width: 220, height: RowHeight.default)
          .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(L.strong))
        }
        .padding(.horizontal, 24).frame(height: 52)
        if shown.isEmpty {
          Text(tr("一致するツールはありません")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 16)], spacing: 16) {
              ForEach(shown, id: \.path) { card($0) }
            }
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 24)
          }.clairScroller()
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(C.canvas)
      .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(dropping ? L.ring : .clear, lineWidth: 1).padding(4))
      .dropDestination(for: URL.self) { urls, _ in
        let paths = urls.filter(\.isFileURL).map(\.path).filter(HTMLTools.isHTML)
        guard !paths.isEmpty else { return false }
        add(paths)
        reload()
        return true
      } isTargeted: { dropping = $0 }
      .onAppear(perform: reload)
    }

    private func reload() { tools = HTMLTools.list() }

    private func card(_ tool: HTMLTools.Tool) -> some View {
      Button { open(tool.path) } label: {
        VStack(spacing: 0) {
          // ponytail: read on every body pass like the tool pane (HTMLWebView reloads only when the text changed).
          HTMLWebView(html: (try? String(contentsOfFile: tool.path, encoding: .utf8)) ?? "",
                      directory: HTMLPreviewPane.directory(root: nil, path: tool.path), thumbnail: true)
            .frame(height: 150).frame(maxWidth: .infinity)
          Rectangle().fill(L.hairlineSoft).frame(height: 1)
          HStack(spacing: 7) {
            Image(systemName: HTMLToolsSidebar.mode).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
            Text(tool.name).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textPrimary).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            Text(tool.builtin ? tr("標準") : tr("マイツール")).font(SidebarStyle.detail).foregroundStyle(C.textMuted)
          }
          .padding(.horizontal, 10).frame(height: 34)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(L.strong))
        .contentShape(Rectangle())
      }
      .buttonStyle(HoverWashStyle(radius: Radius.card))
      .help(tool.path)
      .accessibilityLabel(tool.name)
      .clairContextMenu(menus) { HTMLToolsSidebar.menu(tool, open: open, removed: reload) }
    }
  }
#endif
