#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairShared
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color

  /// ADR-0036 (T1): the chat pane's ground, a step darker than the editor's `canvas`, and the shades drawn on it (Design
  /// canvas `ChatComposer` / `ChatWorking`). Literal colours: only the chat pane uses them.
  enum ChatTone {
    static let ground = rgb(0x23272e)
    static let well = rgb(0x1c2026)
    static let card = rgb(0x2a2e36)
    static let island = rgb(0x2c3139)
    static let bubble = rgb(0x353a44)
    static let line = rgb(0x363b45)
    /// The primary button is white.
    static let ink = rgb(0xf2f2f4)
    private static func rgb(_ v: Int) -> Color {
      Color(red: Double(v >> 16 & 0xff) / 255, green: Double(v >> 8 & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }
  }

  /// ADR-0035 / ADR-0036: a Claude Code conversation in its own pane. One reading column as wide as the pane (your messages as cards,
  /// bubble-less Markdown replies, folded tool calls, and what it is doing under the last reply) under a top line with where it runs, over an input box whose row always shows the
  /// mode, the context, and the model and effort. The terminal stays canonical: 「ターミナルで開く」 hands it over.
  struct ClaudeChatView: View {
    let tabID: String
    /// nil: no process for this pane (a restored pane); 「再開」 starts one with `--resume`.
    let session: ClaudeChatSession?
    let fontSize: CGFloat
    /// Where the chat runs, shown top right (`Project · branch`).
    var place = ""
    /// ADR-0036: before the first send, where the chat opens (chips in the composer); nil once it has started.
    var placing: ChatPlace? = nil
    /// The editor's selection, offered as 「選択中 L–M」 (sent as `@path#Lm-n`; ✕ sets it aside).
    var selection: EditorContext? = nil
    let onStart: () -> Void
    let onOpenInTerminal: () -> Void
    @State private var inputHeight: CGFloat = 24
    @State private var dropping = false

    var body: some View {
      GeometryReader { g in
        let narrow = g.size.width <= 440
        VStack(spacing: 0) {
          topBar(narrow: narrow)
          if let session {
            // Empty: a short question and the input box in the middle; the composer keeps its identity (and focus) on first send.
            let empty = session.transcript.items.isEmpty
            if empty {
              Spacer(minLength: 0)
              Text(tr("何をしますか？")).font(.system(size: fontSize + 4, weight: .semibold)).foregroundStyle(C.textPrimary).padding(.bottom, 12)
            } else {
              ChatTranscriptView(transcript: session.transcript, fontSize: fontSize, answer: { session.answer($0, $1) },
                status: status(session), since: session.turnStarted, inset: narrow ? 12 : 24)
            }
            composer(session, narrow: narrow)
            if empty { Spacer(minLength: 0); Spacer(minLength: 0) }  // a little above the middle
          } else {
            VStack(spacing: 12) {
              Text(tr("このチャットのプロセスは終了しています")).font(.system(size: fontSize)).foregroundStyle(C.textTertiary)
              Button(action: onStart) { Label(tr("チャットを再開"), systemImage: "arrow.uturn.forward").padding(.horizontal, 14).frame(height: RowHeight.control) }
                .buttonStyle(.hoverWash).foregroundStyle(C.textSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
          }
        }
      }
      .background(ChatTone.ground)
      .onDrop(of: [.fileURL], isTargeted: $dropping) { providers in
        for provider in providers {
          _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in attach([url]) }
          }
        }
        return session.map { !$0.stopped } == true
      }
      .overlay {
        if dropping, session.map({ !$0.stopped }) == true {
          RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous).strokeBorder(C.debugBlue.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .background(C.debugBlue.opacity(0.1), in: RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous))
            .overlay {
              VStack(spacing: 6) {
                Image(systemName: "square.and.arrow.down").font(.system(size: 20)).foregroundStyle(C.debugBlueText)
                Text(tr("放すと添付")).font(.system(size: fontSize, weight: .semibold)).foregroundStyle(C.textPrimary)
                Text(tr("画像は画像として、ほかはパスで渡す")).font(.system(size: fontSize - 2)).foregroundStyle(C.textTertiary)
              }
            }.padding(12).allowsHitTesting(false)
        }
      }
    }

    // MARK: Top: where the chat runs

    private func topBar(narrow: Bool) -> some View {
      HStack(spacing: 4) {
          Spacer(minLength: 0)
          if !narrow, !place.isEmpty {
            Text(verbatim: place).font(.system(size: fontSize - 3)).foregroundStyle(C.textTertiary).lineLimit(1)
          }
          Menu {
            Button(tr("ターミナルで開く"), action: onOpenInTerminal).disabled(session?.started != true)
            if let session { Button(tr("セッション ID をコピー")) { copyToPasteboard(session.sessionID) } }
          } label: { Image(systemName: "ellipsis") }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .foregroundStyle(C.textTertiary).frame(width: 28, height: 28).help(tr("このチャット"))
      }.padding(.horizontal, 12).padding(.top, 10).frame(height: 56)
    }

    /// What the chat is doing, shown where the next reply appears (like Claude Code's own spinner line); idle and a
    /// pending permission (its card is already in the flow) show nothing.
    private func status(_ s: ClaudeChatSession) -> (label: String, tint: Color)? {
      if !s.transcript.pending.isEmpty { return nil }
      if s.stopped { return (tr("止まりました"), C.danger) }
      guard s.transcript.running else { return nil }
      switch s.transcript.items.last?.kind {
      case .tool(let t)? where t.result == nil: return ("\(t.name) " + t.summary, C.success)
      case .text(_, true)?: return (tr("書いています"), C.success)
      default: return (tr("考えています"), C.success)
      }
    }

    static func elapsed(_ t: TimeInterval) -> String {
      let s = max(0, Int(t))
      return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: Input box and its row

    private func composer(_ s: ClaudeChatSession, narrow: Bool) -> some View {
      VStack(alignment: .leading, spacing: 8) {
        if let q = s.queued { queuedChip(q.text, s) }
        composerBox(s, narrow: narrow)
      }
      .padding(.horizontal, narrow ? 12 : 24).padding(.bottom, 16).padding(.top, 4)
    }

    /// 「終わったら送る」: the message waiting for the running turn; ✕ puts it back in the input box.
    private func queuedChip(_ text: String, _ s: ClaudeChatSession) -> some View {
      HStack(spacing: 8) {
        Text(tr("終わったら送る")).font(.system(size: fontSize - 3)).foregroundStyle(C.textTertiary)
        Text(verbatim: text.replacingOccurrences(of: "\n", with: " ")).font(.system(size: fontSize - 2)).foregroundStyle(C.textSecondary)
          .lineLimit(1).truncationMode(.tail)
        Button { s.unqueue() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).frame(width: 22, height: 22) }
          .buttonStyle(.plain).foregroundStyle(C.textTertiary).help(tr("取り消す")).accessibilityLabel(tr("取り消す"))
      }
      .padding(.leading, 14).padding(.trailing, 6).frame(height: 32)
      .background(ChatTone.card, in: Capsule()).overlay(Capsule().strokeBorder(ChatTone.line))
      .padding(.leading, 4)
    }

    private func composerBox(_ s: ClaudeChatSession, narrow: Bool) -> some View {
      VStack(alignment: .leading, spacing: 12) {
        if let placing, !s.started { ChatPlaceChips(place: placing, session: s, fontSize: fontSize) }
        let picked = offered(s)
        if !s.images.isEmpty || !s.files.isEmpty || picked != nil {
          ScrollView(.horizontal) {
            HStack(spacing: 8) {
              if let picked, let sel = selection {
                FileChip(path: sel.path, fontSize: fontSize, lines: (sel.startLine, sel.endLine)) { s.usedSelection = picked }
              }
              ForEach(Array(s.images.enumerated()), id: \.offset) { index, image in ImageChip(image: image) { s.images.remove(at: index) } }
              ForEach(s.files, id: \.self) { path in FileChip(path: path, fontSize: fontSize) { s.files.removeAll { $0 == path } } }
            }
          }.scrollIndicators(.never)
        }
        ChatComposer(
          text: Bindable(s).draft, height: $inputHeight,
          placeholder: s.transcript.running ? tr("作業中でも追加で頼めます") : s.transcript.items.isEmpty ? tr("何を進めますか？") : tr("Clair Agent に頼む"),
          fontSize: fontSize,
          // As in the CLI: Ctrl+C stops a running turn, otherwise clears the input; Esc stops a running turn.
          onSubmit: { submit(s) },
          onInterrupt: {
            if s.transcript.running { s.interrupt() } else { s.draft = ""; s.images = []; s.files = []; s.pastes = [:] }
            return true
          },
          onEscape: { guard s.transcript.running else { return false }; s.interrupt(); return true },
          onImage: { s.images.append($0) }, onFiles: { attach($0) },
          onText: { text in
            guard let token = ClaudeChat.pasteToken(text, number: s.pastes.count + 1) else { return nil }
            s.pastes[token] = text
            return token
          },
          onCycleMode: { s.setMode(s.settings.mode.next) }
        ).frame(height: min(max(inputHeight, 24), 240))
        HStack(spacing: narrow ? 4 : 8) {
          Button(action: choose) {
            Image(systemName: "plus").font(.system(size: 15, weight: .medium)).frame(width: 32, height: 32)
              .background(ChatTone.bubble, in: Circle())
          }.buttonStyle(.plain).foregroundStyle(C.textSecondary).help(tr("画像・ファイルを添付")).accessibilityLabel(tr("添付"))
          ModeButton(session: s, fontSize: fontSize, narrow: narrow)
          Spacer(minLength: 0)
          ContextButton(session: s, fontSize: fontSize)
          ModelButton(
            settings: s.settings, current: s.transcript.model, fontSize: fontSize, narrow: narrow, note: tr("作業中に変えると、次の依頼から効く"),
            setModel: s.setModel, setEffort: s.setEffort)
          if s.transcript.running, !hasInput(s) {
            Button { s.interrupt() } label: {
              RoundedRectangle(cornerRadius: 3).fill(ChatTone.ground).frame(width: 11, height: 11)
                .frame(width: 32, height: 32).background(ChatTone.ink, in: Circle())
            }.buttonStyle(.plain).help(tr("止める (Esc / Ctrl+C)")).accessibilityLabel(tr("止める"))
          } else {
            let ok = canSend(s)
            Button { submit(s) } label: {
              Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(ok ? ChatTone.ground : C.textMuted)
                .frame(width: 32, height: 32).background(ok ? ChatTone.ink : ChatTone.line, in: Circle())
            }.buttonStyle(.plain).disabled(!ok).help(s.transcript.running ? tr("終わったら送る (Return)") : tr("送信 (Return)")).accessibilityLabel(tr("送信"))
          }
        }.frame(height: 32)
      }
      .padding(.leading, 16).padding(.trailing, 12).padding(.top, 14).padding(.bottom, 12)
      .background(ChatTone.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ChatTone.line, lineWidth: 1))
      .shadow(color: .black.opacity(0.35), radius: 15, y: 10)
    }

    private func hasInput(_ s: ClaudeChatSession) -> Bool {
      !(s.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && s.images.isEmpty && s.files.isEmpty)
    }

    /// During a turn a send waits for it to end (「終わったら送る」).
    private func canSend(_ s: ClaudeChatSession) -> Bool { !s.stopped && hasInput(s) }

    /// The selection's mention (`path#Lm-n`) while it is offered: a non-empty selection not sent or set aside yet.
    private func offered(_ s: ClaudeChatSession) -> String? {
      guard let sel = selection, sel.selectedText != nil else { return nil }
      let key = "\(sel.path)#L\(sel.startLine)-\(sel.endLine)"
      return key == s.usedSelection || s.files.contains(key) ? nil : key
    }

    private func submit(_ s: ClaudeChatSession) {
      guard canSend(s) else { return }
      if let picked = offered(s) { s.files.append(picked); s.usedSelection = picked }
      // A new worktree is made on the first send; the chat then moves there and sends from its new pane.
      if !s.started, let placing, let branch = s.newBranch { placing.sendInWorktree(branch); return }
      s.sendDraft()
    }

    /// Images become image blocks; anything else (a file, a folder) is mentioned by path.
    private func attach(_ urls: [URL]) {
      guard let s = session else { return }
      for url in urls where url.isFileURL {
        if let image = ChatImage.from(url) { s.images.append(image) } else if !s.files.contains(url.path) { s.files.append(url.path) }
      }
    }

    private func choose() {
      let panel = NSOpenPanel()
      panel.canChooseFiles = true; panel.canChooseDirectories = true; panel.allowsMultipleSelection = true
      if panel.runModal() == .OK { attach(panel.urls) }
    }
  }

  /// ADR-0036 (canvas `ChatWhere`): where a new chat opens, until its first send. A managed worktree is its own Project,
  /// so choosing another Project or an existing worktree moves the (still empty) chat there; a new worktree is created
  /// on the first send.
  struct ChatPlace {
    /// Projects a chat can open in (not worktrees), in titlebar order.
    let projects: [WorkbenchProject]
    /// The Project the chat is in, and the repository Project it belongs to (itself unless it is a worktree).
    let current: WorkbenchProject
    let base: WorkbenchProject
    /// `base`'s open managed worktrees.
    let worktrees: [WorkbenchProject]
    let isRepo: Bool
    let move: (WorkbenchProject) -> Void
    let sendInWorktree: (String) -> Void
    /// 「フォルダを選ぶ」: open a folder as a Project and move the chat there.
    let chooseFolder: () -> Void
  }

  private struct ChatPlaceChips: View {
    let place: ChatPlace
    let session: ClaudeChatSession
    let fontSize: CGFloat
    @State private var projectsOpen = false
    @State private var whereOpen = false

    /// 「Project なし」: the chat stays in this pane but runs in `~/Projects`.
    private var noProject: Bool { session.cwd == WorkbenchState.workdir && session.cwd != place.current.path }

    private var location: String {
      if let b = session.newBranch { return tr("新しい worktree") + " " + b }
      if place.current.origin != nil { return place.current.branch ?? place.current.displayName }
      return tr("Project のルート")
    }

    var body: some View {
      HStack(spacing: 6) {
        Text(tr("開く場所")).font(.system(size: fontSize - 4)).foregroundStyle(C.textMuted)
        chip(noProject ? tr("Project なし") : place.base.displayName, icon: noProject ? "house" : "square.fill",
             tint: noProject ? C.textSecondary : projectTint(place.base.name)) { projectsOpen.toggle() }
          .popover(isPresented: $projectsOpen, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 2) {
              ForEach(place.projects, id: \.name) { p in
                PopoverRow(selected: p.name == place.base.name && !noProject, fontSize: fontSize) {
                  projectsOpen = false
                  session.cwd = place.current.path
                  if p.name != place.current.name { place.move(p) }
                } label: {
                  Image(systemName: "square.fill").font(.system(size: fontSize - 6)).foregroundStyle(projectTint(p.name))
                  VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: p.displayName).foregroundStyle(C.textPrimary)
                    Text(verbatim: (p.path as NSString).abbreviatingWithTildeInPath).font(.system(size: fontSize - 4)).foregroundStyle(C.textTertiary)
                  }
                }
              }
              Divider().padding(.vertical, 4).padding(.horizontal, 6)
              PopoverRow(selected: noProject, fontSize: fontSize) {
                projectsOpen = false; session.newBranch = nil; session.cwd = WorkbenchState.workdir
              } label: {
                Image(systemName: "house").font(.system(size: fontSize - 4)).frame(width: 16).foregroundStyle(C.textSecondary)
                VStack(alignment: .leading, spacing: 1) {
                  Text(tr("Project なし")).foregroundStyle(C.textPrimary)
                  Text(tr("~/Projects で開く")).font(.system(size: fontSize - 4)).foregroundStyle(C.textTertiary)
                }
              }
              PopoverRow(selected: false, fontSize: fontSize) {
                projectsOpen = false; session.cwd = place.current.path; place.chooseFolder()
              } label: {
                Image(systemName: "ellipsis").font(.system(size: fontSize - 4)).frame(width: 16).foregroundStyle(C.textSecondary)
                VStack(alignment: .leading, spacing: 1) {
                  Text(tr("フォルダを選ぶ")).foregroundStyle(C.textPrimary)
                  Text(tr("Project として開いてから始める")).font(.system(size: fontSize - 4)).foregroundStyle(C.textTertiary)
                }
              }
            }.padding(6).frame(width: 300)
          }
        if place.isRepo, !noProject {
          chip(location, icon: session.newBranch != nil || place.current.origin != nil ? "arrow.triangle.branch" : "smallcircle.filled.circle") { whereOpen.toggle() }
            .popover(isPresented: $whereOpen, arrowEdge: .top) { whereMenu.padding(6).frame(width: 320) }
        }
        Spacer(minLength: 0)
      }
    }

    @ViewBuilder private var whereMenu: some View {
      VStack(alignment: .leading, spacing: 2) {
        PopoverRow(selected: place.current.origin == nil && session.newBranch == nil, fontSize: fontSize) {
          session.newBranch = nil; whereOpen = false
          if place.current.name != place.base.name { place.move(place.base) }
        } label: {
          Image(systemName: "smallcircle.filled.circle").frame(width: 16).foregroundStyle(C.textSecondary)
          VStack(alignment: .leading, spacing: 1) {
            Text(tr("Project のルート")).foregroundStyle(C.textPrimary)
            Text(tr("今の作業ツリーで直接")).font(.system(size: fontSize - 4)).foregroundStyle(C.textTertiary)
          }
        }
        if place.current.origin == nil {
          PopoverRow(selected: session.newBranch != nil, fontSize: fontSize) {
            if session.newBranch == nil { session.newBranch = ClaudeChat.branchSuggestion(session.draft) }
          } label: {
            Image(systemName: "arrow.triangle.branch").frame(width: 16).foregroundStyle(C.textSecondary)
            VStack(alignment: .leading, spacing: 1) {
              Text(tr("新しい worktree")).foregroundStyle(C.textPrimary)
              Text(tr("送った時点で枝を切り、Clair の管理領域に置く")).font(.system(size: fontSize - 4)).foregroundStyle(C.textTertiary)
            }
          }
          if session.newBranch != nil {
            TextField(tr("枝の名前"), text: Binding(get: { session.newBranch ?? "" }, set: { session.newBranch = $0 }))
              .textFieldStyle(.roundedBorder).font(.system(size: fontSize - 2, design: .monospaced)).padding(.horizontal, 9).padding(.bottom, 4)
              .onSubmit { whereOpen = false }
          }
        }
        if !place.worktrees.isEmpty {
          Text(tr("既存の worktree")).font(.system(size: fontSize - 4, weight: .semibold)).foregroundStyle(C.textMuted).padding(.horizontal, 9).padding(.top, 6)
          ForEach(place.worktrees, id: \.name) { w in
            PopoverRow(selected: w.name == place.current.name && session.newBranch == nil, fontSize: fontSize) {
              session.newBranch = nil; whereOpen = false
              if w.name != place.current.name { place.move(w) }
            } label: {
              Image(systemName: "arrow.triangle.branch").frame(width: 16).foregroundStyle(C.textSecondary)
              Text(verbatim: w.branch ?? w.displayName).font(.system(size: fontSize - 2, design: .monospaced)).foregroundStyle(C.textPrimary)
            }
          }
        }
      }
    }

    private func chip(_ title: String, icon: String, tint: Color = C.textSecondary, action: @escaping () -> Void) -> some View {
      Button(action: action) {
        HStack(spacing: 5) {
          Image(systemName: icon).font(.system(size: fontSize - 6)).foregroundStyle(tint)
          Text(verbatim: title).lineLimit(1).truncationMode(.middle)
          Image(systemName: "chevron.down").font(.system(size: fontSize - 7, weight: .bold)).foregroundStyle(C.textMuted)
        }.font(.system(size: fontSize - 3)).foregroundStyle(C.textSecondary).padding(.horizontal, 12).frame(height: RowHeight.default)
          .background(ChatTone.island, in: Capsule()).overlay(Capsule().strokeBorder(ChatTone.line)).contentShape(Capsule())
      }.buttonStyle(.plain)
    }
  }

  /// The mode pill: what Claude Code may do without asking. ⇧⇥ in the input cycles it in the same order.
  private struct ModeButton: View {
    let session: ClaudeChatSession
    let fontSize: CGFloat
    let narrow: Bool
    @State private var open = false

    static func label(_ m: ClaudeChat.Mode) -> String {
      switch m {
      case .manual: tr("毎回聞く")
      case .acceptEdits: tr("編集は任せる")
      case .auto: tr("自動")
      case .plan: tr("計画だけ")
      }
    }

    static func detail(_ m: ClaudeChat.Mode) -> String {
      switch m {
      case .manual: tr("ファイルの変更もコマンドも確認する")
      case .acceptEdits: tr("ファイルの変更は聞かない")
      case .auto: tr("安全かどうかを Claude Code が判断し、危ないものだけ聞く")
      case .plan: tr("読んで計画を出す。変更はしない")
      }
    }

    static func icon(_ m: ClaudeChat.Mode) -> String {
      switch m {
      case .manual: "shield"
      case .acceptEdits: "pencil"
      case .auto: "bolt"
      case .plan: "list.bullet"
      }
    }

    var body: some View {
      let mode = session.settings.mode
      Button { open.toggle() } label: {
        HStack(spacing: 5) {
          Image(systemName: Self.icon(mode)).font(.system(size: fontSize - 3, weight: .semibold))
          Text(Self.label(mode)).lineLimit(1)
          if !narrow {
            Text(verbatim: "⇧⇥").font(.system(size: fontSize - 5, design: .monospaced)).foregroundStyle(C.textTertiary)
              .padding(.horizontal, 4).padding(.vertical, 1).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 4))
          }
        }.font(.system(size: fontSize - 2)).foregroundStyle(C.textPrimary)
          .padding(.horizontal, narrow ? 10 : 12).frame(height: RowHeight.control)
          .overlay(Capsule().strokeBorder(Color.white.opacity(0.14)))
          .contentShape(Capsule())
      }.buttonStyle(.plain).help(tr("モード (⇧⇥ で切り替え)")).accessibilityLabel(tr("モード: %@", Self.label(mode)))
        .popover(isPresented: $open, arrowEdge: .top) {
          VStack(alignment: .leading, spacing: 2) {
            ForEach(ClaudeChat.Mode.allCases, id: \.self) { m in
              PopoverRow(selected: m == mode, fontSize: fontSize) {
                session.setMode(m); open = false
              } label: {
                Image(systemName: Self.icon(m)).frame(width: 16).foregroundStyle(C.textSecondary)
                VStack(alignment: .leading, spacing: 1) {
                  Text(Self.label(m)).foregroundStyle(C.textPrimary)
                  Text(Self.detail(m)).font(.system(size: fontSize - 4)).foregroundStyle(C.textTertiary).fixedSize(horizontal: false, vertical: true)
                }
              }
            }
          }.padding(6).frame(width: 320)
        }
    }
  }

  /// The model and its effort: a chat changes them through Claude Code's own control requests (`set_model`,
  /// `apply_flag_settings`); a Mate's box keeps them for the next request it starts (`todo.run model= effort=`).
  struct ModelButton: View {
    let settings: ClaudeChat.Settings
    /// The model in force when none is chosen (a chat's `system/init`).
    var current: String? = nil
    let fontSize: CGFloat
    let narrow: Bool
    let note: String
    let setModel: (String?) -> Void
    let setEffort: (ClaudeChat.Effort?) -> Void
    @State private var open = false

    static func label(_ e: ClaudeChat.Effort) -> String {
      switch e {
      case .low: tr("低")
      case .medium: tr("中")
      case .high: tr("高")
      case .xhigh: tr("特高")
      case .max: tr("最大")
      }
    }

    var body: some View {
      let model = ClaudeChat.shownModel(chosen: settings.model, current: current).map { ClaudeChat.modelName($0, short: narrow) } ?? tr("既定のモデル")
      Button { open.toggle() } label: {
        HStack(spacing: 4) {
          Text(verbatim: model).lineLimit(1)
          if let e = settings.effort { Text(verbatim: "·").foregroundStyle(C.textMuted); Text(Self.label(e)) }
          if !narrow { Image(systemName: "chevron.down").font(.system(size: fontSize - 6, weight: .bold)) }
        }.font(.system(size: fontSize - 2)).foregroundStyle(C.textSecondary).padding(.horizontal, narrow ? 6 : 10).frame(height: RowHeight.control).contentShape(Capsule())
      }.buttonStyle(.plain).help(tr("モデルと effort")).accessibilityLabel(tr("モデル: %@", model))
        .popover(isPresented: $open, arrowEdge: .top) {
          VStack(alignment: .leading, spacing: 2) {
            header(tr("モデル"))
            PopoverRow(selected: settings.model == nil, fontSize: fontSize) { setModel(nil) } label: {
              Text(tr("既定")).foregroundStyle(C.textPrimary)
              if settings.model == nil, let m = current { Text(verbatim: ClaudeChat.modelName(m)).foregroundStyle(C.textTertiary) }
            }
            ForEach(ClaudeChat.models, id: \.self) { m in
              PopoverRow(selected: settings.model == m, fontSize: fontSize) { setModel(m) } label: {
                Text(verbatim: ClaudeChat.modelName(m)).foregroundStyle(C.textPrimary)
                if ClaudeChat.isAlias(m) { Text(tr("最新")).foregroundStyle(C.textTertiary) }
              }
            }
            header("effort").padding(.top, 6)
            HStack(spacing: 2) {
              ForEach(ClaudeChat.Effort.allCases, id: \.self) { e in
                let on = settings.effort == e
                Button { setEffort(on ? nil : e) } label: {
                  Text(Self.label(e)).font(.system(size: fontSize - 3, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? C.textPrimary : C.textTertiary).frame(maxWidth: .infinity).frame(height: RowHeight.default)
                    .background(on ? ChatTone.line : .clear, in: RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
              }
            }.padding(3).background(ChatTone.well, in: RoundedRectangle(cornerRadius: 8)).padding(.horizontal, 6)
            Text(note).font(.system(size: fontSize - 4)).foregroundStyle(C.textTertiary).padding(.horizontal, 9).padding(.vertical, 4)
          }.padding(6).frame(width: 300)
        }
    }

    private func header(_ t: String) -> some View {
      Text(t).font(.system(size: fontSize - 4, weight: .semibold)).foregroundStyle(C.textMuted).padding(.horizontal, 9).padding(.top, 4)
    }
  }

  /// How full the context window is, as a ring; 80 % and above turns amber. Opens the breakdown and 「今すぐ要約する」.
  private struct ContextButton: View {
    let session: ClaudeChatSession
    let fontSize: CGFloat
    @State private var open = false

    var body: some View {
      if let c = session.transcript.context {
        // Shown in 5 % steps so the number does not flicker with every turn.
        let shown = min(100, c.percentage / 5 * 5)
        let tint = c.percentage >= 80 ? C.attention : C.textSecondary
        Button { open.toggle() } label: {
          HStack(spacing: 5) {
            ZStack {
              Circle().stroke(ChatTone.line, lineWidth: 2.4)
              Circle().trim(from: 0, to: CGFloat(min(c.percentage, 100)) / 100).stroke(tint, style: StrokeStyle(lineWidth: 2.4, lineCap: .round)).rotationEffect(.degrees(-90))
            }.frame(width: 13, height: 13)
            Text(verbatim: "\(shown)%")
          }.font(.system(size: fontSize - 2).monospacedDigit()).foregroundStyle(tint).padding(.horizontal, 8).frame(height: RowHeight.control).contentShape(Capsule())
        }.buttonStyle(.plain).help(tr("文脈")).accessibilityLabel(tr("文脈 %@", "\(c.percentage)%"))
          .popover(isPresented: $open, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 8) {
              HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: "\(c.percentage)%").font(.system(size: fontSize + 6, weight: .bold))
                Text(verbatim: "\(Self.k(c.used)) / \(Self.k(c.window))").font(.system(size: fontSize - 3)).foregroundStyle(C.textTertiary)
              }
              ForEach(c.parts.prefix(5), id: \.name) { p in
                HStack {
                  Text(verbatim: p.name).foregroundStyle(C.textSecondary)
                  Spacer()
                  Text(verbatim: Self.k(p.tokens)).font(.system(size: fontSize - 4, design: .monospaced)).foregroundStyle(C.textTertiary)
                }.font(.system(size: fontSize - 3))
              }
              Button {
                session.send("/compact", images: []); open = false
              } label: {
                Text(tr("今すぐ要約する")).font(.system(size: fontSize - 2)).foregroundStyle(C.textPrimary).frame(maxWidth: .infinity).frame(height: RowHeight.control)
                  .background(ChatTone.line, in: RoundedRectangle(cornerRadius: Radius.control))
              }.buttonStyle(.plain).disabled(session.stopped || session.transcript.running)
              Text(tr("一杯に近づくと Claude Code が自動で要約する。")).font(.system(size: fontSize - 4)).foregroundStyle(C.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            }.padding(16).frame(width: 290)
          }
      }
    }

    static func k(_ n: Int) -> String { n >= 1000 ? "\(n / 1000)k" : "\(n)" }
  }

  /// One choice in the composer row's popovers.
  private struct PopoverRow<Label: View>: View {
    let selected: Bool
    let fontSize: CGFloat
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var hovered = false
    var body: some View {
      Button(action: action) {
        HStack(alignment: .center, spacing: 8) {
          label()
          Spacer(minLength: 4)
          if selected { Image(systemName: "checkmark").font(.system(size: fontSize - 4, weight: .bold)).foregroundStyle(C.textPrimary) }
        }.font(.system(size: fontSize - 2)).padding(.horizontal, 10).padding(.vertical, 8)
          .background(selected || hovered ? Color.white.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: Radius.control))
          .contentShape(Rectangle())
      }.buttonStyle(.plain).onHover { hovered = $0 }.accessibilityAddTraits(selected ? .isSelected : [])
    }
  }

  /// A file or folder to mention by path.
  struct FileChip: View {
    let path: String
    let fontSize: CGFloat
    /// An editor selection's lines: shown as 「L–M 選択中」.
    var lines: (Int, Int)? = nil
    let remove: () -> Void
    var body: some View {
      HStack(spacing: 6) {
        Image(systemName: path.hasSuffix("/") || (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true ? "folder" : "doc")
          .font(.system(size: fontSize - 3))
        Text(verbatim: (path as NSString).lastPathComponent + (lines.map { " \($0.0)–\($0.1)" } ?? ""))
          .font(.system(size: fontSize - 3, design: .monospaced)).lineLimit(1)
        if lines != nil { Text(tr("選択中")).font(.system(size: fontSize - 4)).foregroundStyle(C.textMuted) }
        Button(action: remove) { Image(systemName: "xmark").font(.system(size: fontSize - 5, weight: .bold)).frame(width: 18, height: 18) }
          .buttonStyle(.plain).foregroundStyle(C.textMuted).help(tr("添付を外す")).accessibilityLabel(tr("添付を外す"))
      }.foregroundStyle(C.textSecondary).padding(.leading, 9).padding(.trailing, 4).frame(height: 30)
        .background(ChatTone.island, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(ChatTone.line))
        .help(path)
    }
  }

  /// A pasted image waiting to be sent: thumbnail with ×.
  struct ImageChip: View {
    let image: ClaudeChat.Image
    var height: CGFloat? = nil
    let remove: () -> Void
    var body: some View {
      ZStack(alignment: .topTrailing) {
        if let data = Data(base64Encoded: image.base64), let ns = NSImage(data: data) {
          let h = height ?? 52, w = height == nil || ns.size.height <= 0 ? h : min(max(ns.size.width / ns.size.height * h, h / 2), h * 2)
          Image(nsImage: ns).resizable().scaledToFill().frame(width: w, height: h)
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
    var status: (label: String, tint: Color)? = nil
    var since: Date? = nil
    /// The column's side margin, the input box's own, so cards and the box share their edges.
    var inset: CGFloat = 12

    var body: some View {
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 16) {
            let runs = ClaudeChat.Transcript.runs(transcript.items)
            ForEach(Array(runs.enumerated()), id: \.element.first!.id) { index, run in
              if case .tool = run[0].kind {
                ToolGroup(tools: run.compactMap { if case .tool(let t) = $0.kind { t } else { nil } }, fontSize: fontSize,
                  live: transcript.running && index == runs.count - 1)
              } else {
                row(run[0], previous: index > 0 ? runs[index - 1].last : nil)
              }
            }
            if let status { statusLine(status) }
            Color.clear.frame(height: 1).id("end")
          }
          .padding(.horizontal, inset).padding(.top, 8).padding(.bottom, 24).clairScroller()
        }
          .onChange(of: transcript) { proxy.scrollTo("end", anchor: .bottom) }
          .onAppear { proxy.scrollTo("end", anchor: .bottom) }
      }
    }

    /// 「✻ 考えています 0:12 · Esc で止める」 under the last reply.
    private func statusLine(_ status: (label: String, tint: Color)) -> some View {
      let live = status.tint != C.danger
      return HStack(spacing: 8) {
        Image(systemName: "asterisk").font(.system(size: fontSize - 1, weight: .bold)).foregroundStyle(live ? C.attention : status.tint)
          .symbolEffect(.pulse, isActive: live)
        Text(status.label).foregroundStyle(live ? C.textSecondary : status.tint).lineLimit(1).truncationMode(.tail)
        if live, let since {
          TimelineView(.periodic(from: .now, by: 1)) { t in
            Text(ClaudeChatView.elapsed(t.date.timeIntervalSince(since)) + " · " + tr("Esc で止める")).monospacedDigit().foregroundStyle(C.textMuted)
          }
        }
      }
      .font(.system(size: fontSize - 1)).padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func row(_ item: ClaudeChat.Transcript.Item, previous: ClaudeChat.Transcript.Item?) -> some View {
      switch item.kind {
      case .user(let text, let images):
        UserCard(text: text, images: images, fontSize: fontSize).padding(.top, previous == nil ? 0 : 12)
      case .text(let text, _):
        VStack(alignment: .leading, spacing: 12) {
          ForEach(Array(MarkdownPreview.parse(text).enumerated()), id: \.offset) { _, b in ChatBlock(block: b.block, size: fontSize) }
        }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, startsRun(previous) ? 12 : 0)
      case .thinking(let text): Folded(title: tr("途中経過 %@ 件", 1), text: text, fontSize: fontSize)
      case .tool(let tool): ToolRow(tool: tool, fontSize: fontSize)  // only through `ToolGroup` (`runs`)
      case .permission(let p, let decision):
        PermissionCard(permission: p, decision: decision, fontSize: fontSize) { answer(p, $0) }
      case .notice(let text, let isError):
        Text(text).font(.system(size: fontSize - 2)).foregroundStyle(isError ? C.danger : C.textTertiary)
          .padding(.horizontal, 10).padding(.vertical, 4).background(ChatTone.island, in: Capsule())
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

  /// Your message. Like an IDE agent panel (owner, 2026-12-08): a full-width card in the same flow, not a bubble. A long
  /// one shows its head with 「続きを表示」, as Claude Code does and as the history chat's `Turn` does.
  private struct UserCard: View {
    let text: String
    let images: Int
    let fontSize: CGFloat
    @State private var expanded = false

    var body: some View {
      let head = ClaudeChat.folded(text)
      VStack(alignment: .leading, spacing: 4) {
        if images > 0 {
          Label(tr("画像 %@ 枚", images), systemImage: "photo").font(.system(size: fontSize - 3)).foregroundStyle(C.textMuted)
        }
        if !text.isEmpty {
          Text(inline(expanded ? text : head ?? text)).font(.system(size: fontSize)).lineSpacing(Typography.chatLeading(fontSize)).foregroundStyle(C.textPrimary).textSelection(.enabled)
        }
        if head != nil {
          Button { expanded.toggle() } label: {
            HStack(spacing: 4) {
              Image(systemName: "chevron.down").font(.system(size: fontSize - 6, weight: .semibold)).rotationEffect(.degrees(expanded ? 180 : 0))
              Text(expanded ? tr("折りたたむ") : tr("続きを表示"))
            }.contentShape(Rectangle())
          }.buttonStyle(.plain).font(.system(size: fontSize - 3)).foregroundStyle(C.textTertiary).padding(.top, 2)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12)  // text on the input text's line
        .background(ChatTone.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(ChatTone.line))
    }
  }

  /// Consecutive tool calls as one line: 「2 つ読み、1 つ書き換え」 folded, the rows open. Open while the turn is on it.
  private struct ToolGroup: View {
    let tools: [ClaudeChat.Transcript.ToolUse]
    let fontSize: CGFloat
    let live: Bool
    @State private var expanded: Bool?

    var body: some View {
      let open = expanded ?? live
      VStack(alignment: .leading, spacing: 6) {
        Button { expanded = !open } label: {
          HStack(spacing: 8) {
            let failed = tools.contains(where: \.isError)
            Image(systemName: failed ? "exclamationmark.circle" : live && tools.last?.result == nil ? "circle.dotted" : "checkmark")
              .font(.system(size: fontSize - 4, weight: .bold)).foregroundStyle(failed ? C.danger : C.success).frame(width: 14)
            Text(ClaudeChat.toolSummary(tools.map(\.name))).foregroundStyle(C.textSecondary)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: fontSize - 6, weight: .semibold)).foregroundStyle(C.textMuted)
              .rotationEffect(.degrees(open ? 90 : 0))
          }.font(.system(size: fontSize - 2)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityValue(open ? tr("折りたたむ") : tr("続きを表示"))
        if open { ForEach(tools, id: \.useID) { ToolRow(tool: $0, fontSize: fontSize) } }
      }.padding(.vertical, 2)  // a plain line in the flow, no card (owner, 2026-12-08)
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
      }.padding(.vertical, 4)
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
      }.padding(16).background(C.surfaceHover, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(decision == nil ? C.attention.opacity(0.7) : C.divider.opacity(0.6), lineWidth: 1))
    }

    private func button(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
      Button(action: action) {
        Text(title).font(.system(size: fontSize - 2, weight: .medium)).foregroundStyle(tint).padding(.horizontal, 14).frame(height: RowHeight.control)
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
    /// Ctrl+C: true when it handled the key (stopped the turn or cleared the input).
    let onInterrupt: () -> Bool
    /// Esc (not while the IME composes): true when it stopped a running turn.
    let onEscape: () -> Bool
    let onImage: (ClaudeChat.Image) -> Void
    /// Files copied in Finder (⌘V): mentioned by path, or attached when they are images.
    let onFiles: ([URL]) -> Void
    /// Pasted text: the token to insert instead when it is long (Claude Code's 「[Pasted text #1 +42 lines]」), else nil.
    let onText: (String) -> String?
    /// ⇧⇥: the next permission mode, as in Claude Code's own TUI.
    let onCycleMode: () -> Void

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
      tv.onSubmit = onSubmit; tv.onInterrupt = onInterrupt; tv.onEscape = onEscape; tv.onImage = onImage; tv.onFiles = onFiles; tv.onText = onText; tv.onCycleMode = onCycleMode
      tv.placeholder = placeholder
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
    var onEscape: () -> Bool = { false }
    var onImage: (ClaudeChat.Image) -> Void = { _ in }
    var onFiles: ([URL]) -> Void = { _ in }
    var onText: (String) -> String? = { _ in nil }
    var onCycleMode: () -> Void = {}
    var placeholder = ""

    override func insertBacktab(_ sender: Any?) { onCycleMode() }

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
      let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
      if mods == .control, event.charactersIgnoringModifiers == "c", onInterrupt() { return }
      // Esc while composing cancels the conversion; only otherwise does it stop the turn.
      if event.keyCode == 53, mods.isEmpty, !hasMarkedText(), onEscape() { return }
      super.keyDown(with: event)
    }

    override func paste(_ sender: Any?) {
      let files = ChatImage.files(.general)
      if !files.isEmpty { onFiles(files) } else if let image = ChatImage.from(.general) { onImage(image) }
      else if let text = NSPasteboard.general.string(forType: .string), let token = onText(text) { insertText(token, replacementRange: selectedRange()) }
      else { super.paste(sender) }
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
