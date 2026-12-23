#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairShared
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line
  private typealias W = DesignTokens.Wash

  // The board screen (ADR-0031, #82): the TODO board, one agent per card.

  func statusLabel(_ s: AgentSession.Status) -> (String, Color) {
    switch s {
    case .running: (tr("実行中"), C.success)
    case .attention: (tr("入力待ち"), C.attention)
    case .blocked: (tr("承認・回答待ち"), C.attention)
    case .done: (tr("完了"), C.success)
    case .idle: (tr("待機中"), C.textMuted)
    case .exited(let c): (tr("終了 %@", c.map(String.init) ?? "?"), c == 0 ? C.textMuted : C.danger)
    }
  }

  /// Inline Markdown (bold, code, links) for a chat line; falls back to the raw text.
  func inline(_ s: String) -> AttributedString {
    (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
  }

  func copyToPasteboard(_ s: String) {
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string)
  }

  /// A Markdown block in chat (concierge and history): headings sized for a conversation, code as a card,
  /// images never loaded; everything else is the Markdown preview's own block view. `size` is the body size.
  struct ChatBlock: View {
    let block: MarkdownBlock
    let size: CGFloat

    var body: some View {
      switch block {
      case .heading(let level, let text):
        Text(inline(text)).font(.system(size: size * [1.33, 1.2, 1.07, 1, 1, 1][level - 1], weight: .semibold))
          .foregroundStyle(C.textPrimary).padding(.top, 6)
      case .code(let language, let text) where !(language.lowercased() == "mermaid" && MermaidDiagram.parse(text) != nil):
        CodeCard(language: language, text: text, size: size - 2)
      case .image(let alt, let source):
        // The chat has no Project file to resolve against, so images stay what they are.
        Label(alt.isEmpty ? source : alt, systemImage: "photo").font(.system(size: size - 2)).foregroundStyle(C.textMuted)
      default:
        MarkdownBlockView(block: block, root: "", path: "", scale: size / 13, ink: C.textPrimary).lineSpacing(Typography.chatLeading(size))
      }
    }
  }

  private struct CodeCard: View {
    let language: String
    let text: String
    /// Code size; the header is chrome type.
    let size: CGFloat
    @State private var copied = false

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        HStack {
          Text(verbatim: language.isEmpty ? "code" : language).font(Typography.font(Typography.chrome, family: .mono)).foregroundStyle(C.textTertiary)
          Spacer(minLength: 0)
          Button {
            copyToPasteboard(text); copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
          } label: {
            Label(copied ? tr("コピーしました") : tr("コピー"), systemImage: copied ? "checkmark" : "doc.on.doc")
              .padding(.horizontal, 6).frame(height: 22)
          }.buttonStyle(.hoverWash).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
        }
        .padding(.leading, 12).padding(.trailing, 6).frame(height: RowHeight.control).background(W.soft)
        Rectangle().fill(L.hairline).frame(height: 1)
        // Long lines wrap so a command is never cut off at the card's edge (2026-12-21 owner).
        Text(verbatim: text).font(.system(size: size, design: .monospaced)).lineSpacing(3).foregroundStyle(C.code)
          .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 12).padding(.vertical, 12)
      }
      .background(C.panel)
      .clipShape(RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous).strokeBorder(L.hairline))
    }
  }

  /// A hairline box: the board's one surface (cards, chips, action buttons). Flat, no shadow, no tint.
  private struct Boxed: ViewModifier {
    var fill: Color = .clear
    var line: Color = L.strong
    var radius: CGFloat = Radius.card
    func body(content: Content) -> some View {
      content
        .background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(line))
        .contentShape(Rectangle())
    }
  }

  /// An agent pane with its title and the daemon session key that reads its screen.
  typealias BoardAgent = (session: AgentSession, title: String, key: String)

  /// Mounts a pane's surface once, out of sight, so its screen can be read before any Project showed the pane
  /// (a kept surface stays live off-window, and the tile only reads kept ones).
  // ponytail: the PTY takes this host's fixed size until the pane's own host resizes it; read the daemon journal into a headless VT to avoid that.
  private struct WarmSurface: NSViewRepresentable {
    let key: String
    let cwd: String
    final class Coordinator { weak var host: NSView? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> ClairGhosttySurfaceView { ClairGhosttySurfaceView.borrow(key: key, cwd: cwd).view }
    func updateNSView(_ nsView: ClairGhosttySurfaceView, context: Context) { context.coordinator.host = nsView.superview }
    static func dismantleNSView(_ nsView: ClairGhosttySurfaceView, coordinator: Coordinator) {
      // A pane or the quick look may have taken the surface meanwhile; only our own host lets go of it.
      guard nsView.superview == nil || nsView.superview === coordinator.host else { return }
      nsView.removeFromSuperview()
    }
  }

  /// Draws the screens of agents whose terminals are out of sight, unseen, for as long as they are listed.
  struct WarmScreens: View {
    let agents: [BoardAgent]
    @State private var live: Set<String> = []

    var body: some View {
      ZStack {
        ForEach(agents.filter { live.contains($0.key) }, id: \.key) { a in
          WarmSurface(key: a.key, cwd: a.session.cwd).frame(width: 720, height: 420)
        }
      }
      .opacity(0).allowsHitTesting(false).frame(width: 0, height: 0).accessibilityHidden(true)
      // Attaching to a dead key would start its agent again.
      .task(id: agents.map(\.key)) {
        let keys = agents.map(\.key)
        live = await Task.detached { Set(keys.filter(ClairDaemonLauncher.hasLiveShell)) }.value
      }
    }
  }

  /// An agent tab in the vertical tab column, with the board card's window onto its screen. Always: the tab and its
  /// screen are one card, clicked anywhere to focus the pane; folded, the screen becomes a minimap of the same height,
  /// so rows do not move. Hover: the card floats beside the tab.
  struct AgentTabScreen: ViewModifier {
    let agent: BoardAgent?
    let always: Bool
    let compact: Bool
    let selected: Bool
    let hovered: Bool
    let activate: () -> Void
    let onHover: (Bool) -> Void

    func body(content: Content) -> some View {
      if let agent, always {
        VStack(alignment: .leading, spacing: 0) {
          content.environment(\.clairTabCardHovered, hovered)
          CardScreen(agent: agent, path: "", minimap: compact, lines: CardScreen.tabLines).padding([.horizontal, .bottom], compact ? 0 : 6)
            .contentShape(Rectangle()).onTapGesture(perform: activate)
        }
        // The whole card is the hover target, title and screen alike.
        .background(hovered ? DesignTokens.Glass.capsuleFill : .clear, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .onHover(perform: onHover)
        .modifier(Boxed(fill: compact ? .clear : selected ? C.surfaceActive : C.surfaceHover, line: compact ? .clear : selected ? L.ring : L.hairline))
      } else if let agent, !compact {
        content.onHover(perform: onHover)
          .popover(isPresented: .constant(hovered), arrowEdge: .trailing) {
            CardScreen(agent: agent, path: "", lines: CardScreen.tabLines).frame(width: 360).padding(8)
          }
      } else { content }
    }
  }

  /// A card's window onto its agent: the last lines of the pane's screen, read once a second (no colour, read-only).
  /// A card without an agent shows the start of its TODO body.
  struct CardScreen: View {
    let agent: BoardAgent?
    let path: String
    /// Draw the rows as bars, for the folded column's icon-wide card.
    var minimap = false
    /// Screen rows shown: the board card keeps 6, the vertical tab column shows more.
    var lines = 6
    @State private var screen = ""
    @State private var head = ""
    @State private var warm = false

    var body: some View {
      let text = agent == nil ? head : screen
      Group {
        if minimap, let agent {
          ScreenMinimap(text: text, lines: lines, waiting: agent.session.status == .blocked || agent.session.status == .attention)
        } else if !text.isEmpty || agent != nil {
          Text(verbatim: text).font(.system(size: 9, design: .monospaced)).foregroundStyle(C.textSecondary)
            .lineLimit(agent == nil ? 4 : lines)
            // A terminal row is one line: clip it rather than wrap, or a narrow box shows the first wraps, not the last rows.
            .fixedSize(horizontal: agent != nil, vertical: false)
            // minWidth 0: without it the frame grows to the unwrapped row's width and the card spills out of its column.
            .frame(minWidth: 0, maxWidth: .infinity, alignment: agent == nil ? .topLeading : .bottomLeading)
            .frame(height: agent == nil ? nil : CGFloat(lines) * 12, alignment: .bottomLeading)
            .padding(8).clipped()
            .modifier(Boxed(fill: W.soft, line: L.hairline, radius: Radius.control))
        }
      }
      .background {
        if warm, let agent {
          WarmSurface(key: agent.key, cwd: agent.session.cwd).frame(width: 720, height: 420).opacity(0).allowsHitTesting(false)
            .frame(width: 0, height: 0)
        }
      }
      .accessibilityLabel(text)
      .task(id: agent?.key) {
        guard let agent else { return }
        while !Task.isCancelled {
          let read = ClairGhosttySurfaceView.screenText(key: agent.key)
          screen = read.map { Self.tail($0, lines: lines) } ?? ""
          warm = read == nil && ClairGhosttySurfaceView.canBorrow(key: agent.key)
          try? await Task.sleep(for: .seconds(1))
        }
      }
      .task(id: path) { if agent == nil { head = await Task.detached { Self.bodyStart(path) }.value } }
    }

    /// Rows an agent tab's screen shows in the vertical tab column (owner request 2026-12-04: more than the board's 6).
    static let tabLines = 10
    /// The last `lines` rows of a screen read, trailing blanks dropped.
    static func tail(_ text: String, lines: Int) -> String {
      // Walk from the end: only the last `lines` non-blank rows matter, so skip the rest of a tall screen.
      var rows = text.split(separator: "\n", omittingEmptySubsequences: false)[...]
      while let last = rows.last, last.allSatisfy(\.isWhitespace) { rows.removeLast() }
      let kept = rows.suffix(lines).map { row -> Substring in
        var row = row
        while row.last?.isWhitespace == true { row.removeLast() }
        return row
      }
      return kept.joined(separator: "\n")
    }

    /// Columns a minimap bar spans at full width; longer rows are cut there.
    nonisolated static let minimapColumns = 48
    /// Each row of a screen tail as a bar: where its text starts and how long it runs, as fractions of the width.
    /// A blank row is a zero-length bar. Characters are counted, not display cells: close enough for a sketch.
    nonisolated static func bars(_ text: String) -> [(indent: CGFloat, length: CGFloat)] {
      guard !text.isEmpty else { return [] }
      let cols = CGFloat(minimapColumns)
      return text.split(separator: "\n", omittingEmptySubsequences: false).map { row in
        let indent = min(row.prefix { $0 == " " }.count, minimapColumns)
        let length = min(row.count - indent, minimapColumns - indent)
        return (CGFloat(indent) / cols, length > 0 ? CGFloat(length) / cols : 0)
      }
    }

    /// The first lines of a TODO file after its front matter.
    nonisolated static func bodyStart(_ path: String) -> String {
      let rows = ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").split(separator: "\n", omittingEmptySubsequences: false)
      var body = rows[...]
      if rows.first?.trimmingCharacters(in: .whitespaces) == "---",
         let end = rows.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) { body = rows[(end + 1)...] }
      return body.prefix(4).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
  }

  /// A screen tail drawn as one bar per row, the height of `CardScreen`'s text: the folded column's agent card.
  /// It moves while the agent writes and turns the attention colour while it waits on you.
  struct ScreenMinimap: View {
    let text: String
    let lines: Int
    let waiting: Bool

    var body: some View {
      Canvas { ctx, size in
        let pitch = size.height / CGFloat(lines)
        for (i, bar) in CardScreen.bars(text).reversed().enumerated() where bar.length > 0 {
          let y = size.height - CGFloat(i + 1) * pitch + (pitch - 3) / 2
          let rect = CGRect(x: bar.indent * size.width, y: y, width: max(2, bar.length * size.width), height: 3)
          ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(waiting ? C.attention : C.textMuted))
        }
      }
      .frame(height: CGFloat(lines) * 12).padding(8)
      .modifier(Boxed(fill: W.soft, line: waiting ? C.attention.opacity(0.6) : L.hairline, radius: Radius.control))
      .accessibilityHidden(true)
    }
  }

  /// ⌥⌘Y / ⌥⌘N answer the Claude Code permission prompt of the oldest card waiting on you, from either screen;
  /// ⌘] selects the next waiting card on the board. Lives in the titlebar so both screens have it.
  /// What the first ⌥⌘Y shows before anything is sent: whose prompt it is and the end of its screen (the question itself).
  /// A second ⌥⌘Y answers it; untouched for 15 seconds, it goes away and the next ⌥⌘Y shows it again.
  struct AgentApprovalPreview: View {
    let title: String
    let project: String
    let screen: String
    let dismiss: () -> Void

    var body: some View {
      let lines = screen.split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.suffix(12)
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 8) {
          Text(tr("入力待ち")).font(Typography.font(Typography.title)).foregroundStyle(C.attention)
          Text("\(project) · \(title)").font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary).lineLimit(1)
          Spacer(minLength: 0)
          Button(action: dismiss) { Image(systemName: "xmark").font(Typography.font(Typography.chrome)) }
            .buttonStyle(.hoverWash).foregroundStyle(C.textMuted).accessibilityLabel(tr("閉じる"))
        }
        Text(lines.isEmpty ? tr("画面を読めませんでした。カードを開いて確認してください。") : lines.joined(separator: "\n"))
          .font(Typography.font(Typography.chrome, family: .mono)).foregroundStyle(C.textPrimary)
          .frame(maxWidth: .infinity, alignment: .leading).padding(8)
          .background(C.canvas, in: RoundedRectangle(cornerRadius: Radius.card))
        Text(tr("もう一度 ⌥⌘Y で許可、⌥⌘N で拒否")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
      }
      .padding(12).frame(width: 420)
      .background(W.faint).background(C.canvas, in: RoundedRectangle(cornerRadius: Radius.card))
      .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(L.stronger))
      .task { try? await Task.sleep(for: .seconds(15)); dismiss() }
    }
  }

  struct BoardApprovalKeys: View {
    /// Paths of the cards whose agent is blocked.
    let blocked: [String]
    /// The request whose conversation has the keyboard: it is answered first, and ⌘] goes from it to the next blocked one.
    @Binding var selected: String?
    let answer: (String, Bool) -> Void
    @State private var since: [String: Date] = [:]

    // ponytail: "oldest" is first-seen blocked on this screen's clock, not the agent's own report time.
    private var target: String? {
      if let s = selected, blocked.contains(s) { return s }
      return blocked.min { (since[$0] ?? .distantFuture) < (since[$1] ?? .distantFuture) }
    }

    var body: some View {
      ZStack {
        Button("") { if let p = target { answer(p, true) } }.keyboardShortcut("y", modifiers: [.option, .command])
        Button("") { if let p = target { answer(p, false) } }.keyboardShortcut("n", modifiers: [.option, .command])
        Button("") {
          guard !blocked.isEmpty else { return }
          let at = selected.flatMap { blocked.firstIndex(of: $0) } ?? -1
          selected = blocked[(at + 1) % blocked.count]
        }.keyboardShortcut("]", modifiers: .command).disabled(selected == nil)
      }
      .opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
      .onChange(of: blocked, initial: true) { _, now in
        since = Dictionary(uniqueKeysWithValues: now.map { ($0, since[$0] ?? Date()) })
      }
    }
  }
#endif
