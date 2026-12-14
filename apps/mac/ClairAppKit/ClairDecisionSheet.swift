#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairShared
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line

  /// ADR-0041 (DecisionSheet / DecisionSheetStates artboards): an agent's questions about a card, one at a time, in a panel
  /// floating in the window's bottom-right corner. The explanation — why now, what it changes, why the recommendation, the
  /// question's material and the picked option's real look — takes the wide left side; the question itself, its options
  /// and the buttons stay in a narrow right column (owner, 2026-12-06). The owner decides it, asks about it (it goes to the
  /// end of the queue until the agent replies), or sends it back with a reason.
  struct DecisionSheetView: View {
    enum Mode { case consult, sendBack }
    static let reasons = ["前提が違う", "選択肢が足りない", "何を決めたいか分からない"]
    static let delegate = "それは任せる(聞かずに決めて)"

    let sheet: DecisionSheet
    let card: String
    let close: () -> Void
    /// Folded, the sheet is a pill in the corner; its drafts stay in this view's state (owner, 2026-12-07).
    var folded = false
    var unfold: () -> Void = {}
    /// Runs an `ask.*` command for this card (the host adds `card`).
    let run: (String, CommandInput) -> Void
    @State private var picked: [String: Set<String>] = [:]
    @State private var texts: [String: String] = [:]
    @State private var notes: [String: String] = [:]
    @State private var mode: Mode?
    @State private var draft = ""
    @State private var reason: String?
    /// The queue chip the owner clicked; the panel falls back to the head of the queue once that question leaves it.
    @State private var focus: String?
    /// "<question>/<option>" under the pointer: its look stands in for the picked one's on the wide side (下見).
    @State private var peek: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The design system's motion (README, States and motion): `ms` long, or nothing with reduced motion.
    private func ease(_ ms: TimeInterval) -> Animation? { reduceMotion ? nil : .easeOut(duration: ms) }

    private var current: DecisionSheet.Question? {
      guard sheet.state == .pending else { return nil }
      return sheet.questions.first { $0.id == focus && Self.inQueue($0) } ?? sheet.current
    }

    /// Still to be taken in turn: not settled and not away being rewritten.
    private static func inQueue(_ q: DecisionSheet.Question) -> Bool { !q.settled && q.status != .returned }

    /// The right column: the question and what answers it.
    static let mainWidth: CGFloat = 400
    /// The whole sheet at most; the explanation side takes the width the question column leaves (owner, 2026-12-06).
    static let maxWidth: CGFloat = 1120

    private var left: Int { sheet.questions.filter(Self.inQueue).count }

    var body: some View {
      if folded { pill } else { full }
    }

    private var pill: some View {
      Button(action: unfold) {
        HStack(spacing: 8) {
          Circle().fill(sheet.owed > 0 ? C.attention : C.textMuted).frame(width: 6, height: 6)
          Text(sheet.title ?? tr("判断")).font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary).lineLimit(1).frame(maxWidth: 240, alignment: .leading).fixedSize(horizontal: true, vertical: false)
          Text(tr("残り %@ 問", left)).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
          Image(systemName: "chevron.up").font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
        }
        .padding(.horizontal, 14).frame(height: 36).background(C.canvas).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityHint(tr("判断シートを開く"))
    }

    private var full: some View {
      HStack(spacing: 0) {
        if let q = current, hasExplanation(q) {
          ScrollView {
            explanation(q).padding(16).frame(maxWidth: .infinity, alignment: .leading).clairScroller()
          }
          .frame(maxWidth: Self.maxWidth - Self.mainWidth - 1).background(C.panel)
          Rectangle().fill(L.hairlineFaint).frame(width: 1)
        }
        main.frame(width: Self.mainWidth)
      }
      .background(C.canvas)
    }

    private var main: some View {
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 8) {
            Circle().fill(sheet.owed > 0 ? C.attention : C.textMuted).frame(width: 6, height: 6)
            Text(sheet.title ?? tr("判断")).font(Typography.font(Typography.title)).foregroundStyle(C.textPrimary).lineLimit(2)
            Spacer(minLength: 0)
            Text(tr("残り %@ 問", left))
              .font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
            // 見送る: the asking chat is over, so answering is pointless — the whole sheet stops waiting (owner, 2026-12-14).
            if sheet.state == .pending {
              Button { run("ask.dismiss", [:]) } label: {
                Text(tr("見送る")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary).padding(.horizontal, 6).frame(height: 22)
              }.buttonStyle(HoverWashStyle(radius: Radius.control)).help(tr("答えずにシートを片付ける(agent には何も送らない)"))
            }
            Button(action: close) { Image(systemName: "xmark").foregroundStyle(C.textTertiary).frame(width: 22, height: 22) }
              .buttonStyle(HoverWashStyle(radius: Radius.control)).keyboardShortcut(mode == nil ? .cancelAction : nil).accessibilityLabel(tr("閉じる"))
          }
          queue
        }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
        Rectangle().fill(L.hairlineFaint).frame(height: 1)
        // The buttons sit right under the question; only a question taller than the panel scrolls.
        ViewThatFits(in: .vertical) {
          content
          ScrollView { content.clairScroller() }
        }
        if let q = current {
          Rectangle().fill(L.hairlineFaint).frame(height: 1)
          footer(q).padding(.horizontal, 16).frame(height: 52)
        }
        Spacer(minLength: 0)
      }
      // The next question crosses in on the screen budget; the consult / send-back form opens on the overlay one.
      .animation(ease(Motion.screenDuration), value: current?.id)
      .animation(ease(Motion.overlayDuration), value: mode)
    }

    private var content: some View {
      VStack(alignment: .leading, spacing: 10) {
        if let q = current { question(q) } else { finished }
      }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .id(current?.id).transition(.opacity)
    }

    // MARK: the explanation

    private func why(_ q: DecisionSheet.Question) -> [(String, String)] {
      [(tr("なぜいま"), q.context), (tr("変わること"), q.impact), (tr("推奨の理由"), q.reason)]
        .compactMap { k, v in v.flatMap { $0.isEmpty ? nil : (k, $0) } }
    }

    /// The hovered option's look while it has one, else the picked options that carry a real look.
    private func looks(_ q: DecisionSheet.Question) -> [DecisionSheet.Option] {
      let options = (q.options ?? []).filter { $0.html != nil }
      if mode == nil, let hovered = options.first(where: { peek == q.id + "/" + $0.id }) { return [hovered] }
      return options.filter { choice(q).contains($0.id) }
    }

    private var background: String? { sheet.background.flatMap { $0.isEmpty ? nil : $0 } }

    private func hasExplanation(_ q: DecisionSheet.Question) -> Bool {
      background != nil || !why(q).isEmpty || q.html != nil || q.options?.contains { $0.html != nil } == true
    }

    @ViewBuilder private func explanation(_ q: DecisionSheet.Question) -> some View {
      VStack(alignment: .leading, spacing: 16) {
        // そもそも何の仕事で、なぜこのシートか — above every question, so it reads after hours away (owner, 2026-12-07).
        if let b = background { reasonCard("doc.text", tr("そもそも"), b) }
        // The wide side reads as cards (owner, 2026-12-07): なぜいま and 変わること side by side while there is room,
        // 推奨の理由 across the width under them with the option it recommends.
        let pair = [
          q.context.flatMap { $0.isEmpty ? nil : reasonCard("clock", tr("なぜいま"), $0) },
          q.impact.flatMap { $0.isEmpty ? nil : reasonCard("arrow.triangle.branch", tr("変わること"), $0) },
        ].compactMap { $0 }
        if !pair.isEmpty {
          ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) { ForEach(pair.indices, id: \.self) { pair[$0] } }
              .fixedSize(horizontal: false, vertical: true).frame(minWidth: 480, idealWidth: 480, maxWidth: .infinity)
            VStack(spacing: 12) { ForEach(pair.indices, id: \.self) { pair[$0] } }
          }
        }
        if let r = q.reason, !r.isEmpty {
          let picks = (q.options ?? []).filter { q.recommended?.contains($0.id) == true }.map(\.label)
          reasonCard("checkmark.seal", tr("推奨の理由"), r, tint: C.success,
                     badge: picks.isEmpty ? nil : tr("推奨: %@", picks.joined(separator: "、")))
        }
        if let path = q.html { section(tr("資料")) { look(path, height: 520) } }
        ForEach(looks(q), id: \.id) { o in section(tr("「%@」の見た目", o.label)) { look(o.html!, height: 320) } }
      }
    }

    private func reasonCard(_ icon: String, _ title: String, _ text: String, tint: Color? = nil, badge: String? = nil) -> AnyView {
      AnyView(
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 6) {
            Image(systemName: icon).font(Typography.font(Typography.sidebar))
            Text(title).font(Typography.font(Typography.sidebarStrong))
            if let badge {
              Text(badge).font(Typography.font(Typography.sidebarMicro)).foregroundStyle(C.success).lineLimit(1)
                .padding(.horizontal, 6).background(C.success.opacity(0.16), in: Capsule())
            }
          }.foregroundStyle(tint ?? C.textSecondary)
          Text(text).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textPrimary).lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(tint.map { $0.opacity(0.08) } ?? C.canvas, in: RoundedRectangle(cornerRadius: Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(tint.map { $0.opacity(0.35) } ?? L.hairlineFaint))
      )
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
      VStack(alignment: .leading, spacing: 6) {
        Text(title).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
        content()
      }
    }

    // MARK: queue

    /// Settled and sent-back questions first, then the open ones in the order the panel takes them.
    private var queue: some View {
      let order = sheet.questions.filter { $0.settled || $0.status == .returned } + sheet.questions.filter { !$0.settled && $0.status != .returned }
      return ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) { ForEach(order, id: \.id) { chip($0) } }
      }
    }

    private func chip(_ q: DecisionSheet.Question) -> some View {
      let now = q.id == current?.id
      let (tag, tint): (String?, Color?) = switch q.status {
      case .answered: ("✓", C.success)
      case .delegated: (tr("任せた"), C.success)
      case .returned: (tr("書き直し中"), C.danger)
      case .waiting: (tr("相談中"), C.attention)
      case .replied: (tr("返事あり"), C.codeFunc)
      case .open: (nil, nil)
      }
      let label = q.status == .answered ? "✓ " + q.prompt : [q.prompt, tag].compactMap { $0 }.joined(separator: " · ")
      let text = Text(label).font(Typography.font(Typography.sidebarMicro)).lineLimit(1).frame(maxWidth: 180)
        .foregroundStyle(now ? C.textPrimary : tint ?? C.textTertiary)
        .padding(.horizontal, 8).frame(height: 20)
        .background((tint ?? C.surfaceHover).opacity(tint == nil ? 1 : 0.16), in: Capsule())
        .overlay(Capsule().strokeBorder(now ? L.ring : .clear))
        .help(q.prompt)
      // A question still in the queue opens on click (owner, 2026-12-07); answered and sent-back ones are only a record.
      return Group {
        if Self.inQueue(q) {
          Button { reset(); focus = q.id } label: { text }.buttonStyle(HoverWashStyle(radius: 10))
        } else {
          text
        }
      }
    }

    // MARK: the current question

    @ViewBuilder private func question(_ q: DecisionSheet.Question) -> some View {
      if let k = kicker(q) { Text(k).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted) }
      Text(q.prompt).font(Typography.font(Typography.title)).fontWeight(.semibold).foregroundStyle(C.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
      // Asking about or sending back the question is not an answer: the answer controls are shaded and can't be picked.
      Group {
        if q.kind == .text {
          field(tr("任意(空なら agent が決める)"), text: Binding(get: { texts[q.id] ?? "" }, set: { texts[q.id] = $0 }))
        } else {
          VStack(alignment: .leading, spacing: 10) {
            ForEach(Array((q.options ?? []).enumerated()), id: \.element.id) { i, o in
              option(q, o, i).onHover { if $0 { peek = q.id + "/" + o.id } }
            }
          }
          // Cleared only on leaving the whole list, so crossing the gap between two options doesn't flash the picked look.
          .onHover { if !$0 { peek = nil } }
          field(tr("補足(任意)"), text: Binding(get: { notes[q.id] ?? "" }, set: { notes[q.id] = $0 }))
        }
      }
      .disabled(mode != nil).opacity(mode != nil ? 0.4 : 1)
      if !q.thread.isEmpty { thread(q) }
      if let mode { form(mode) }
    }

    private func kicker(_ q: DecisionSheet.Question) -> String? {
      switch q.status {
      case .waiting: tr("agent が返事を書いています")
      case .replied where q.thread.contains(where: { $0.owner && $0.text.hasPrefix("突き返し") }): tr("書き直した問")
      case .replied: tr("相談して戻ってきた問")
      case .open where !q.thread.isEmpty: tr("書き直した問")
      default: nil
      }
    }

    private func choice(_ q: DecisionSheet.Question) -> Set<String> { picked[q.id] ?? Set(q.recommended ?? []) }

    /// ⌥⌘1–9 picks the nth option.
    private func option(_ q: DecisionSheet.Question, _ o: DecisionSheet.Option, _ i: Int) -> some View {
      let on = mode == nil && choice(q).contains(o.id)
      let recommended = q.recommended?.contains(o.id) == true
      return Button {
        var set = choice(q)
        if q.kind == .multi { if on { set.remove(o.id) } else { set.insert(o.id) } } else { set = [o.id] }
        withAnimation(ease(Motion.overlayDuration)) { picked[q.id] = set }
      } label: {
        HStack(alignment: .top, spacing: 8) {
          Image(systemName: q.kind == .multi ? (on ? "checkmark.square.fill" : "square") : (on ? "largecircle.fill.circle" : "circle"))
            .font(Typography.font(Typography.chrome)).foregroundStyle(on ? C.textPrimary : C.textMuted).padding(.top, 1)
            .contentTransition(.symbolEffect(.replace))
          VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
              Text(o.label).font(Typography.font(Typography.chrome)).foregroundStyle(C.textPrimary).fixedSize(horizontal: false, vertical: true)
              if recommended {
                Text(tr("推奨")).font(Typography.font(Typography.sidebarMicro)).foregroundStyle(C.success)
                  .padding(.horizontal, 6).background(C.success.opacity(0.16), in: Capsule())
              }
            }
            if let d = o.detail, !d.isEmpty {
              Text(d).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
          Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8).contentShape(Rectangle())
        .background(on ? C.surfaceActive : .clear, in: RoundedRectangle(cornerRadius: Radius.control))
        .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(on ? L.ring : L.hairlineFaint))
      }
      .buttonStyle(HoverWashStyle(radius: Radius.control))
      .keyboardShortcut(i < 9 ? KeyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: [.option, .command]) : nil)
      .help(i < 9 ? "⌥⌘\(i + 1)" : "")
      .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// A question's material or an option's real look: a screenshot at its own size (scaled down only to fit), or an HTML
    /// page in the HTML preview pane's WebView.
    @ViewBuilder private func look(_ path: String, height: CGFloat) -> some View {
      let isImage = ["png", "jpg", "jpeg", "gif", "webp"].contains((path as NSString).pathExtension.lowercased())
      Group {
        if isImage, let image = NSImage(contentsOfFile: path) {
          Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            .frame(maxWidth: image.size.width, maxHeight: image.size.height).frame(maxWidth: .infinity)
            .padding(8).accessibilityLabel(tr("実際の見た目"))
        } else if !isImage, let text = try? String(contentsOfFile: path, encoding: .utf8) {
          HTMLWebView(html: text, directory: URL(fileURLWithPath: DecisionSheet.folder(card: card), isDirectory: true))
            .frame(height: height).accessibilityLabel(tr("実際の見た目"))
        }
      }
      .background(C.panel, in: RoundedRectangle(cornerRadius: Radius.control))
      .clipShape(RoundedRectangle(cornerRadius: Radius.control))
      .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(L.strong))
    }

    private func thread(_ q: DecisionSheet.Question) -> some View {
      VStack(alignment: .leading, spacing: 6) {
        ForEach(Array(q.thread.enumerated()), id: \.offset) { _, m in
          VStack(alignment: .leading, spacing: 1) {
            Text(m.owner ? tr("あなた") : "agent").font(Typography.font(Typography.sidebarMicro)).foregroundStyle(C.textMuted)
            Text(m.text).font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary).fixedSize(horizontal: false, vertical: true)
              .textSelection(.enabled)
          }
          .padding(.horizontal, 9).padding(.vertical, 6)
          .background(m.owner ? C.codeFunc.opacity(0.14) : C.surfaceHover, in: RoundedRectangle(cornerRadius: Radius.control))
          .frame(maxWidth: .infinity, alignment: m.owner ? .trailing : .leading)
        }
      }
      .padding(8).overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(L.hairlineFaint))
    }

    @ViewBuilder private func form(_ mode: Mode) -> some View {
      switch mode {
      case .consult:
        Text(tr("この問について agent に聞く(送ると列の最後に回ります)")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
      case .sendBack:
        Text(tr("突き返す理由(agent が問を書き直して出し直します)")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
        // ponytail: two fixed rows sized for the 400pt question column; a flow layout if the presets grow.
        HStack(spacing: 6) { ForEach(Self.reasons, id: \.self, content: reasonChip) }
        reasonChip(Self.delegate)
      }
      field(mode == .consult ? tr("例: B にしたら何が変わる?") : tr("理由(任意)"), text: $draft)
    }

    private func reasonChip(_ r: String) -> some View {
      Button { withAnimation(ease(Motion.overlayDuration)) { reason = reason == r ? nil : r } } label: {
        Text(tr(r)).font(Typography.font(Typography.chrome)).lineLimit(1).fixedSize()
          .foregroundStyle(reason == r ? C.canvas : C.textSecondary)
          .padding(.horizontal, 10).frame(height: 24)
          .background(reason == r ? C.textPrimary : .clear, in: Capsule())
          .overlay(Capsule().strokeBorder(reason == r ? .clear : L.stronger))
      }.buttonStyle(HoverWashStyle(radius: 12)).accessibilityAddTraits(reason == r ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: footer

    @ViewBuilder private func footer(_ q: DecisionSheet.Question) -> some View {
      HStack(spacing: 8) {
        switch mode {
        case nil:
          button(tr("この問について聞く")) { mode = .consult }.keyboardShortcut("a", modifiers: [.option, .command]).help("⌥⌘A")
          button(tr("突き返す")) { mode = .sendBack }.keyboardShortcut("r", modifiers: [.option, .command]).help("⌥⌘R")
          Spacer(minLength: 0)
          button(tr("これで決める"), fill: C.textPrimary) { decide(q) }.keyboardShortcut(.return, modifiers: .command).help("⌘Return")
        case .consult?:
          button(tr("やめる")) { reset() }.keyboardShortcut(.cancelAction)
          Spacer(minLength: 0)
          button(tr("送って次の問へ"), fill: C.textPrimary) {
            run("ask.consult", ["question": .string(q.id), "text": .string(draft)]); reset()
          }.keyboardShortcut(.return, modifiers: .command).disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        case .sendBack?:
          button(tr("やめる")) { reset() }.keyboardShortcut(.cancelAction)
          Spacer(minLength: 0)
          button(tr("突き返して次の問へ"), fill: C.danger) {
            let note = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            let delegate = reason == Self.delegate
            let why = [delegate ? nil : reason, note.isEmpty ? nil : note].compactMap { $0 }.joined(separator: ": ")
            run("ask.return", ["question": .string(q.id), "reason": .string(why), "delegate": .bool(delegate)]); reset()
          }.keyboardShortcut(.return, modifiers: .command)
            .disabled(reason == nil && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
    }

    private func reset() { mode = nil; draft = ""; reason = nil }

    private func decide(_ q: DecisionSheet.Question) {
      let answer = q.kind == .text ? [texts[q.id] ?? ""] : q.options?.map(\.id).filter(choice(q).contains) ?? []
      let enc = JSONEncoder()
      let a = String(decoding: (try? enc.encode([q.id: answer])) ?? Data("{}".utf8), as: UTF8.self)
      let n = String(decoding: (try? enc.encode(notes[q.id].map { [q.id: $0] } ?? [:])) ?? Data("{}".utf8), as: UTF8.self)
      run("ask.answer", ["answers": .string(a), "notes": .string(n)])
    }

    private var finished: some View {
      let rewriting = sheet.questions.contains { $0.status == .returned }
      return VStack(alignment: .leading, spacing: 8) {
        Text(rewriting ? tr("agent が問を書き直しています") : tr("回答済み")).font(Typography.font(Typography.title)).fontWeight(.semibold)
          .foregroundStyle(C.textPrimary)
        Text(rewriting ? tr("書き直した問が届くと、この窓の列に戻ります。答えた問は1問ずつ agent に届いています。") : sheet.summary)
          .font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary).fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
      }
    }

    private func button(_ title: String, fill: Color? = nil, action: @escaping () -> Void) -> some View {
      Button(action: action) {
        Text(title).font(Typography.font(fill == nil ? Typography.chrome : Typography.chromeStrong))
          .foregroundStyle(fill == nil ? C.textSecondary : C.canvas)
          .padding(.horizontal, 12).frame(height: RowHeight.default)
          .background(fill ?? .clear, in: RoundedRectangle(cornerRadius: Radius.control))
          .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(fill == nil ? L.stronger : .clear))
          .modifier(DimWhenDisabled())
      }.buttonStyle(HoverWashStyle(radius: Radius.control))
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
      TextField(placeholder, text: text, axis: .vertical).lineLimit(1...6).textFieldStyle(.plain)
        .font(Typography.font(Typography.chrome)).foregroundStyle(C.textPrimary)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(L.strong))
    }
  }

  /// A button that can't be pressed yet (送って次の問へ with nothing written) reads as such: 40%, like the shaded options.
  private struct DimWhenDisabled: ViewModifier {
    @Environment(\.isEnabled) private var enabled
    func body(content: Content) -> some View { content.opacity(enabled ? 1 : 0.4) }
  }
#endif
