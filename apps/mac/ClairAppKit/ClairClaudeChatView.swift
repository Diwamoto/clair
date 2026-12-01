#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairShared
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color

  /// ADR-0035: the chat tab of a Claude Code conversation, in the history chat's vocabulary (user bubbles on the right,
  /// bubble-less Markdown replies, folded progress) with a live input box and inline permission cards. The terminal stays
  /// the canonical surface: 「ターミナルで開く」 hands the same conversation to it.
  struct ClaudeChatView: View {
    let tabID: String
    /// nil: no process for this tab (a restored tab); 「再開」 starts one with `--resume`.
    let session: ClaudeChatSession?
    let fontSize: CGFloat
    let onStart: () -> Void
    let onOpenInTerminal: () -> Void
    @State private var draft = ""
    @State private var images: [ClaudeChat.Image] = []
    @State private var inputHeight: CGFloat = 24

    var body: some View {
      VStack(spacing: 0) {
        header
        if let session {
          ChatTranscriptView(transcript: session.transcript, fontSize: fontSize, answer: { session.answer($0, $1) })
          composer(session)
        } else {
          VStack(spacing: 12) {
            Text(tr("このチャットのプロセスは終了しています")).font(.system(size: fontSize)).foregroundStyle(C.textTertiary)
            Button(action: onStart) { Label(tr("チャットを再開"), systemImage: "arrow.uturn.forward").padding(.horizontal, 10).frame(height: 28) }
              .buttonStyle(.hoverWash).foregroundStyle(C.textSecondary)
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity).background(C.canvas)
    }

    private var header: some View {
      HStack(spacing: 10) {
        ProviderAvatar(provider: .claude, size: 28)
        VStack(alignment: .leading, spacing: 4) {
          Text(tr("Claude Code チャット")).font(.system(size: fontSize, weight: .semibold)).foregroundStyle(C.textPrimary)
          HStack(spacing: 4) {
            if let session {
              let (label, tint) = status(session)
              chip(label, tint: tint)
              if let m = session.transcript.model { chip(m) }
              Button { copyToPasteboard(session.sessionID) } label: {
                Label(String(session.sessionID.prefix(8)), systemImage: "doc.on.doc").labelStyle(.titleAndIcon)
              }.buttonStyle(.plain).font(.system(size: fontSize - 2, design: .monospaced)).foregroundStyle(C.textTertiary)
                .help(tr("セッション ID をコピー: %@", session.sessionID)).accessibilityLabel(tr("セッション ID をコピー"))
            }
          }
        }
        Spacer(minLength: 0)
        Button(action: onOpenInTerminal) { Label(tr("ターミナルで開く"), systemImage: "terminal") }
          .buttonStyle(.hoverWash).disabled(session == nil)
          .help(tr("このチャットを終了し、同じ会話を claude --resume でターミナルに開く"))
      }.padding(.horizontal, 12).padding(.vertical, 8).background(C.chromeRaised)
    }

    private func status(_ s: ClaudeChatSession) -> (String, Color) {
      if !s.alive { return (tr("終了済み"), C.textMuted) }
      if !s.transcript.pending.isEmpty { return statusLabel(.blocked) }
      return s.transcript.running ? statusLabel(.running) : statusLabel(.idle)
    }

    private func chip(_ text: String, tint: Color? = nil) -> some View {
      HStack(spacing: 4) {
        if let tint { Circle().fill(tint).frame(width: 6, height: 6) }
        Text(text).lineLimit(1)
      }.font(.system(size: fontSize - 2)).foregroundStyle(C.textTertiary)
        .padding(.horizontal, 8).padding(.vertical, 2)
        .background(C.canvas, in: RoundedRectangle(cornerRadius: Radius.control))
        .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(C.divider.opacity(0.6), lineWidth: 1))
    }

    // MARK: Input

    private func composer(_ session: ClaudeChatSession) -> some View {
      let running = session.transcript.running
      return VStack(alignment: .leading, spacing: 6) {
        if !images.isEmpty {
          HStack(spacing: 8) {
            ForEach(Array(images.enumerated()), id: \.offset) { index, image in
              ImageChip(image: image) { images.remove(at: index) }
            }
          }
        }
        HStack(alignment: .bottom, spacing: 8) {
          ChatComposer(
            text: $draft, height: $inputHeight, placeholder: tr("Claude Code にメッセージ (Return で送信、Shift+Return で改行)"), fontSize: fontSize,
            onSubmit: { submit(session) }, onInterrupt: { session.interrupt(); return session.transcript.running },
            onImage: { images.append($0) }
          ).frame(height: min(max(inputHeight, 24), 180))
          if running {
            Button { session.interrupt() } label: { Image(systemName: "stop.circle.fill").font(.system(size: 22)) }
              .buttonStyle(.plain).foregroundStyle(C.textSecondary).help(tr("中断 (Ctrl+C)")).accessibilityLabel(tr("中断"))
          } else {
            Button { submit(session) } label: { Image(systemName: "arrow.up.circle.fill").font(.system(size: 22)) }
              .buttonStyle(.plain).foregroundStyle(canSend(session) ? C.textPrimary : C.textMuted)
              .disabled(!canSend(session)).help(tr("送信 (Return)")).accessibilityLabel(tr("送信"))
          }
        }
      }.padding(.horizontal, 12).padding(.vertical, 10)
        .background(C.chromeRaised, in: RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous))
        .padding(.horizontal, 24).padding(.bottom, 16).padding(.top, 4)
        .frame(maxWidth: 760 + 48).frame(maxWidth: .infinity)
    }

    private func canSend(_ s: ClaudeChatSession) -> Bool {
      s.alive && !(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && images.isEmpty)
    }

    private func submit(_ s: ClaudeChatSession) {
      guard canSend(s) else { return }
      s.send(draft.trimmingCharacters(in: .whitespacesAndNewlines), images: images)
      draft = ""; images = []
    }
  }

  /// A pasted image waiting to be sent: thumbnail with ×.
  struct ImageChip: View {
    let image: ClaudeChat.Image
    let remove: () -> Void
    var body: some View {
      ZStack(alignment: .topTrailing) {
        if let data = Data(base64Encoded: image.base64), let ns = NSImage(data: data) {
          Image(nsImage: ns).resizable().scaledToFill().frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: Radius.control)).accessibilityLabel(tr("添付画像"))
        }
        Button(action: remove) { Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(C.textPrimary, C.chromeRaised) }
          .buttonStyle(.plain).offset(x: 5, y: -5).help(tr("添付を外す")).accessibilityLabel(tr("添付を外す"))
      }.padding(.top, 4).padding(.trailing, 4)
    }
  }

  /// The conversation. Split from the view so an offscreen render can feed it a captured transcript.
  struct ChatTranscriptView: View {
    let transcript: ClaudeChat.Transcript
    let fontSize: CGFloat
    let answer: (ClaudeChat.Permission, ClaudeChat.Answer) -> Void

    var body: some View {
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 12) {
            if transcript.items.isEmpty { empty }
            ForEach(Array(transcript.items.enumerated()), id: \.element.id) { index, item in
              row(item, previous: index > 0 ? transcript.items[index - 1] : nil)
            }
            Color.clear.frame(height: 1).id("end")
          }
          .padding(.horizontal, 24).padding(.vertical, 24)
          .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.clairScroller()
          .onChange(of: transcript) { proxy.scrollTo("end", anchor: .bottom) }
          .onAppear { proxy.scrollTo("end", anchor: .bottom) }
      }
    }

    private var empty: some View {
      VStack(spacing: 8) {
        Text(tr("Claude Code とチャットします")).font(.system(size: fontSize + 1, weight: .semibold)).foregroundStyle(C.textSecondary)
        Text(tr("チャットでは /model や /resume のピッカー、Shift+Tab のモード切替、Esc Esc の巻き戻し、@ のファイル補完、ステータスライン、mod の UI は使えません。スラッシュコマンドはテキストとして送られます。ターミナルで開くと同じ会話を続けられます。"))
          .font(.system(size: fontSize - 3)).foregroundStyle(C.textMuted).multilineTextAlignment(.center).frame(maxWidth: 480)
      }.frame(maxWidth: .infinity).padding(.top, 80)
    }

    @ViewBuilder private func row(_ item: ClaudeChat.Transcript.Item, previous: ClaudeChat.Transcript.Item?) -> some View {
      switch item.kind {
      case .user(let text, let images):
        VStack(alignment: .trailing, spacing: 4) {
          if images > 0 {
            Label(tr("画像 %@ 枚", images), systemImage: "photo").font(.system(size: fontSize - 3)).foregroundStyle(C.textMuted)
          }
          if !text.isEmpty {
            Text(inline(text)).font(.system(size: fontSize)).lineSpacing(3).foregroundStyle(C.textPrimary).textSelection(.enabled)
              .padding(.horizontal, 16).padding(.vertical, 10)
              .background(C.surfaceActive, in: RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous))
          }
        }.frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, 120).padding(.top, previous == nil ? 0 : 12)
      case .text(let text, _):
        VStack(alignment: .leading, spacing: 10) {
          if startsRun(previous) {
            HStack(spacing: 8) {
              ProviderAvatar(provider: .claude, size: 24)
                .background(AgentHistory.Provider.claude.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
              Text(AgentHistory.Provider.claude.rawValue).font(.system(size: fontSize - 2, weight: .semibold)).foregroundStyle(C.textPrimary)
            }
          }
          ForEach(Array(MarkdownPreview.parse(text).enumerated()), id: \.offset) { _, b in ChatBlock(block: b.block, size: fontSize) }
        }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, startsRun(previous) ? 12 : 0)
      case .thinking(let text): Folded(title: tr("途中経過 %@ 件", 1), text: text, fontSize: fontSize)
      case .tool(let tool): ToolRow(tool: tool, fontSize: fontSize)
      case .permission(let p, let decision): PermissionCard(permission: p, decision: decision, fontSize: fontSize) { answer(p, $0) }
      case .notice(let text, let isError):
        Text(text).font(.system(size: fontSize - 2)).foregroundStyle(isError ? C.danger : C.textTertiary)
          .padding(.horizontal, 10).padding(.vertical, 4).background(C.surfaceActive.opacity(0.7), in: Capsule())
          .frame(maxWidth: .infinity)
      }
    }

    /// The Claude mark and name show once at the top of a run, like the history chat.
    private func startsRun(_ previous: ClaudeChat.Transcript.Item?) -> Bool {
      guard let previous else { return true }
      if case .user = previous.kind { return true }
      if case .notice = previous.kind { return true }
      return false
    }
  }

  /// The history chat's 「途中経過」 fold, for a thinking block.
  private struct Folded: View {
    let title: String
    let text: String
    let fontSize: CGFloat
    @State private var expanded = false
    var body: some View {
      VStack(alignment: .leading, spacing: 6) {
        Button { expanded.toggle() } label: {
          HStack(spacing: 4) {
            Image(systemName: "chevron.right").font(.system(size: fontSize - 6, weight: .semibold)).rotationEffect(.degrees(expanded ? 90 : 0))
            Text(title)
          }.contentShape(Rectangle())
        }.buttonStyle(.plain).font(.system(size: fontSize - 3)).foregroundStyle(C.textTertiary)
          .accessibilityValue(expanded ? tr("折りたたむ") : tr("続きを表示"))
        if expanded {
          Text(verbatim: text).font(.system(size: fontSize - 1)).lineSpacing(3).foregroundStyle(C.textTertiary).textSelection(.enabled)
            .padding(.leading, 12).overlay(alignment: .leading) { Rectangle().fill(C.divider).frame(width: 2) }
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  /// A tool call as one row: name and what it acts on; its result opens on click.
  private struct ToolRow: View {
    let tool: ClaudeChat.Transcript.ToolUse
    let fontSize: CGFloat
    @State private var expanded = false

    private var icon: String {
      switch tool.name {
      case "Bash": "terminal"
      case "Read", "Edit", "Write", "MultiEdit", "NotebookEdit": "doc.text"
      case "Grep", "Glob": "magnifyingglass"
      default: "wrench.and.screwdriver"
      }
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 4) {
        Button { expanded.toggle() } label: {
          HStack(spacing: 6) {
            Image(systemName: icon).frame(width: 14).foregroundStyle(tool.isError ? C.danger : C.textMuted)
            Text(verbatim: tool.name).fontWeight(.medium).foregroundStyle(C.textSecondary)
            Text(verbatim: tool.summary).font(.system(size: fontSize - 2, design: .monospaced)).foregroundStyle(C.textTertiary).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            if tool.result != nil {
              Image(systemName: "chevron.right").font(.system(size: fontSize - 6, weight: .semibold)).foregroundStyle(C.textMuted).rotationEffect(.degrees(expanded ? 90 : 0))
            }
          }.contentShape(Rectangle())
        }.buttonStyle(.plain).font(.system(size: fontSize - 2)).disabled(tool.result == nil)
        if expanded, let result = tool.result {
          Text(verbatim: String(result.prefix(4000))).font(.system(size: fontSize - 3, design: .monospaced)).foregroundStyle(C.textTertiary)
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(8)
            .background(C.surfaceActive.opacity(0.5), in: RoundedRectangle(cornerRadius: Radius.control))
        }
      }.padding(.horizontal, 10).padding(.vertical, 6)
        .background(C.surfaceHover, in: RoundedRectangle(cornerRadius: Radius.control))
    }
  }

  /// A `can_use_tool` request. Nothing is allowed until one of these buttons is pressed; until then it stays pending.
  private struct PermissionCard: View {
    let permission: ClaudeChat.Permission
    let decision: ClaudeChat.Transcript.Decision?
    let fontSize: CGFloat
    let answer: (ClaudeChat.Answer) -> Void

    private var verdict: String? {
      switch decision {
      case nil: nil
      case .allowed?: tr("許可しました")
      case .allowedAlways?: tr("このセッションでは常に許可しました")
      case .denied?: tr("拒否しました")
      case .cancelled?: tr("取り消されました")
      }
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 6) {
          Image(systemName: "hand.raised").foregroundStyle(decision == nil ? C.attention : C.textMuted)
          Text(tr("%@ の許可", permission.tool)).fontWeight(.semibold).foregroundStyle(C.textPrimary)
          Spacer(minLength: 0)
          if let verdict { Text(verdict).font(.system(size: fontSize - 3)).foregroundStyle(C.textMuted) }
        }.font(.system(size: fontSize - 1))
        ScrollView {
          Text(verbatim: permission.detail).font(.system(size: fontSize - 2, design: .monospaced)).foregroundStyle(C.textSecondary)
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(maxHeight: 160).padding(8).background(C.canvas, in: RoundedRectangle(cornerRadius: Radius.control))
        if decision == nil {
          HStack(spacing: 8) {
            button(tr("許可"), tint: C.success) { answer(.allow) }
            button(tr("拒否"), tint: C.danger) { answer(.deny) }
            if permission.canAlways { button(tr("このセッションでは常に許可"), tint: C.textTertiary) { answer(.allowAlways) } }
          }
        }
      }.padding(12).background(C.surfaceHover, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(decision == nil ? C.attention.opacity(0.7) : C.divider.opacity(0.6), lineWidth: 1))
    }

    private func button(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
      Button(action: action) {
        Text(title).font(.system(size: fontSize - 2, weight: .medium)).foregroundStyle(tint).padding(.horizontal, 10).frame(height: 26)
          .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: Radius.control))
      }.buttonStyle(.hoverWash)
    }
  }

  // MARK: Input box

  /// The chat's input: Return sends, Shift+Return is a newline, Return while the IME composes only commits, ⌘V of an image
  /// attaches it, Ctrl+C interrupts a running turn. An `NSTextView` because SwiftUI's editors expose none of these.
  private struct ChatComposer: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    let placeholder: String
    let fontSize: CGFloat
    let onSubmit: () -> Void
    /// Ctrl+C: true when it interrupted something (otherwise the key does nothing, as in any text field).
    let onInterrupt: () -> Bool
    let onImage: (ClaudeChat.Image) -> Void

    final class Coordinator: NSObject, NSTextViewDelegate {
      var parent: ChatComposer
      init(_ parent: ChatComposer) { self.parent = parent }
      func textDidChange(_ n: Notification) {
        guard let tv = n.object as? NSTextView else { return }
        parent.text = tv.string
        tv.needsDisplay = true
      }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
      let scroll = NSScrollView()
      scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
      let tv = ComposerTextView()
      tv.delegate = context.coordinator
      tv.isRichText = false; tv.allowsUndo = true; tv.drawsBackground = false
      tv.isVerticallyResizable = true; tv.autoresizingMask = [.width]
      tv.textContainer?.widthTracksTextView = true
      tv.textContainerInset = NSSize(width: 0, height: 2)
      scroll.documentView = tv
      return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
      context.coordinator.parent = self
      guard let tv = scroll.documentView as? ComposerTextView else { return }
      tv.onSubmit = onSubmit; tv.onInterrupt = onInterrupt; tv.onImage = onImage; tv.placeholder = placeholder
      tv.font = .systemFont(ofSize: fontSize)
      tv.textColor = NSColor(C.textPrimary); tv.insertionPointColor = NSColor(C.textPrimary)
      if tv.string != text && !tv.hasMarkedText() { tv.string = text }
      if let layout = tv.layoutManager, let container = tv.textContainer {
        layout.ensureLayout(for: container)
        let h = layout.usedRect(for: container).height + tv.textContainerInset.height * 2
        if abs(h - height) > 0.5 { DispatchQueue.main.async { height = h } }
      }
    }
  }

  private final class ComposerTextView: NSTextView {
    var onSubmit: () -> Void = {}
    var onInterrupt: () -> Bool = { false }
    var onImage: (ClaudeChat.Image) -> Void = { _ in }
    var placeholder = ""

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      DispatchQueue.main.async { [weak self] in if let self, self.window?.firstResponder is NSTextView == false { self.window?.makeFirstResponder(self) } }
    }

    /// Reached for Return only when the IME is not composing (it consumes its own commit), but the rule is kept explicit.
    override func insertNewline(_ sender: Any?) {
      switch ChatReturnKey.action(hasMarkedText: hasMarkedText(), shift: NSApp.currentEvent?.modifierFlags.contains(.shift) == true) {
      case .commit: break
      case .send: onSubmit()
      case .newline: insertNewlineIgnoringFieldEditor(sender)
      }
    }

    /// Shift+Return can arrive as a line break (U+2028); the chat wants a plain newline.
    override func insertLineBreak(_ sender: Any?) { insertNewlineIgnoringFieldEditor(sender) }

    override func keyDown(with event: NSEvent) {
      if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .control, event.charactersIgnoringModifiers == "c", onInterrupt() { return }
      super.keyDown(with: event)
    }

    override func paste(_ sender: Any?) {
      if let image = ChatImage.from(.general) { onImage(image) } else { super.paste(sender) }
    }

    override func draw(_ dirtyRect: NSRect) {
      super.draw(dirtyRect)
      guard string.isEmpty, !hasMarkedText() else { return }
      (placeholder as NSString).draw(
        at: NSPoint(x: textContainer?.lineFragmentPadding ?? 0, y: textContainerInset.height),
        withAttributes: [.font: font ?? NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(C.textMuted)])
    }
  }
#endif
