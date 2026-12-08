#if os(macOS)
  import AppKit
  import ClairShared
  import ClairWorkspace
  import Foundation

  // ADR-0035: the process side of Claude Code's chat view. One `claude -p` stream-json process per chat tab, owned by the
  // GUI (not the daemon, unlike PTY sessions): closing the tab or quitting Clair ends it, and the conversation lives on in
  // Claude's own JSONL, where `claude --resume <id>` (the terminal) or the next chat tab picks it up.

  @MainActor @Observable final class ClaudeChatSession {
    /// The tab id, which is also the Claude Code session id the process is started with.
    let id: String
    /// Where the process runs. Before the first send it can still change (ADR-0036: 「Project なし」 runs in `~/Projects`).
    var cwd: String
    var transcript = ClaudeChat.Transcript()
    var alive = false
    /// A new chat starts its process on the first send (ADR-0036: its place can change until then).
    private(set) var started = false
    /// The process ran and is gone (not merely not started yet).
    var stopped: Bool { started && !alive }
    /// The input box's text and attachments, kept here so they survive the view being rebuilt or the chat moving.
    var draft = ""
    var images: [ClaudeChat.Image] = []
    var files: [String] = []
    /// Long pastes folded into a token in the draft (token → pasted text), expanded on send.
    var pastes: [String: String] = [:]
    /// The editor selection last sent or set aside (`path#Lm-n`), so the same one is not offered again.
    var usedSelection: String?
    /// ADR-0036 「終わったら送る」: what was sent while a turn ran, sent as the next turn once it ends. Stopping the
    /// turn (or the process ending) puts it back in the input box instead.
    var queued: (text: String, images: [ClaudeChat.Image])?
    /// ADR-0036: a new worktree to create and move to on the first send (its branch), or nil.
    var newBranch: String?
    /// ADR-0036: the composer row's mode / model / effort. Changed only by the person's own choice in that row.
    private(set) var settings: ClaudeChat.Settings
    /// When the running turn was sent, for the island's timer.
    private(set) var turnStarted: Date?
    /// A turn ended since the person last had this pane focused (the panel's 完了・未読).
    var unread = false
    /// The id Claude Code reports; the tab id until it does.
    var sessionID: String { transcript.session ?? id }
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var input: FileHandle?
    @ObservationIgnored private var stopping = false
    @ObservationIgnored private var onExit: [@MainActor () -> Void] = []
    @ObservationIgnored private var stderrTail = ""

    init(id: String, cwd: String, settings: ClaudeChat.Settings = ClaudeChatSession.lastUsed) {
      self.id = id; self.cwd = cwd; self.settings = settings
    }

    /// A new chat starts with the mode, model and effort last chosen in any chat.
    /// ponytail: a resumed chat also starts with these (Claude Code does not report a past session's effort); its
    /// `system/init` still shows the model and mode actually in force.
    static var lastUsed: ClaudeChat.Settings {
      get {
        let d = UserDefaults.standard
        return ClaudeChat.Settings(
          mode: d.string(forKey: "clair.chat.mode").flatMap(ClaudeChat.Mode.init) ?? .manual,
          model: d.string(forKey: "clair.chat.model"), effort: d.string(forKey: "clair.chat.effort").flatMap(ClaudeChat.Effort.init))
      }
      set {
        let d = UserDefaults.standard
        d.set(newValue.mode.rawValue, forKey: "clair.chat.mode"); d.set(newValue.model, forKey: "clair.chat.model")
        d.set(newValue.effort?.rawValue, forKey: "clair.chat.effort")
      }
    }

    /// Spawns the user's own `claude` through their login shell, as a terminal agent is, so PATH matches their terminal.
    /// Nothing but the fixed flags and a validated session id reaches the shell line.
    /// ponytail: Clair's IDE variables (`CLAUDE_CODE_SSE_PORT`…) are not passed: a second, diff-tab path to approve an edit
    /// beside the card is not wanted, and selection context is not part of this slice.
    func start(resume: Bool, fork: String? = nil) {
      guard process == nil, AgentProfile.isSessionID(id), fork.map(AgentProfile.isSessionID) ?? true else { return }
      started = true
      signal(SIGPIPE, SIG_IGN)  // a write to a process that just exited must not kill Clair
      let p = Process(), stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
      p.executableURL = URL(fileURLWithPath: "/bin/zsh")
      p.arguments = ["-l", "-i", "-c", "exec claude " + ClaudeChat.arguments(session: id, resume: resume, fork: fork, settings: settings).joined(separator: " ")]
      p.currentDirectoryURL = URL(fileURLWithPath: cwd)
      // ADR-0042: the chat's caller key, so `clair` from this chat asks through the decision sheet and its hooks hand it
      // the chat harness. Clair resolves the caller from this process's pid, not from the variable.
      p.environment = ProcessInfo.processInfo.environment.merging(["CLAIR_TERMINAL_KEY": WorkbenchState.chatKey(id)]) { $1 }
      p.standardInput = stdin; p.standardOutput = stdout; p.standardError = stderr
      let buffer = Lines()
      stdout.fileHandleForReading.readabilityHandler = { [weak self] h in
        let data = h.availableData
        if data.isEmpty { h.readabilityHandler = nil; return }
        let lines = buffer.feed(data)
        // DispatchQueue.main keeps stdout order (a Task per chunk would not promise it).
        DispatchQueue.main.async { MainActor.assumeIsolated { for l in lines { self?.received(ClaudeChat.decode(l)) } } }
      }
      stderr.fileHandleForReading.readabilityHandler = { [weak self] h in
        let data = h.availableData
        if data.isEmpty { h.readabilityHandler = nil; return }
        let text = String(decoding: data, as: UTF8.self)
        DispatchQueue.main.async { MainActor.assumeIsolated { self?.stderrTail = String(((self?.stderrTail ?? "") + text).suffix(600)) } }
      }
      p.terminationHandler = { [weak self] p in
        let code = p.terminationStatus
        DispatchQueue.main.async { MainActor.assumeIsolated { self?.exited(code) } }
      }
      do { try p.run() } catch {
        transcript.ended(tr("Claude Code を起動できません: %@", error.localizedDescription)); return
      }
      process = p; input = stdin.fileHandleForWriting; alive = true
    }

    private func received(_ event: ClaudeChat.Event) {
      transcript.apply(event)
      if case .initialized = event { write(ClaudeChat.contextUsage(id: requestID())) }  // a resumed chat is not empty
      guard case .result = event else { return }
      turnStarted = nil; unread = true
      write(ClaudeChat.contextUsage(id: requestID()))  // the composer's ring, from the turn that just ended
      if let q = queued { queued = nil; send(q.text, images: q.images) }
    }

    private func requestID() -> String { "clair-" + UUID().uuidString.lowercased() }

    func setMode(_ mode: ClaudeChat.Mode) {
      settings.mode = mode; Self.lastUsed = settings
      write(ClaudeChat.setMode(id: requestID(), mode))
    }

    func setModel(_ model: String?) {
      settings.model = model; Self.lastUsed = settings
      write(ClaudeChat.setModel(id: requestID(), model))
    }

    func setEffort(_ effort: ClaudeChat.Effort?) {
      settings.effort = effort; Self.lastUsed = settings
      write(ClaudeChat.setEffort(id: requestID(), effort))
    }

    private func exited(_ code: Int32) {
      alive = false; process = nil; input = nil; turnStarted = nil
      unqueue()
      let tail = stderrTail.trimmingCharacters(in: .whitespacesAndNewlines)
      transcript.ended(stopping ? nil : tr("Claude Code が終了しました (%@)", String(code)) + (tail.isEmpty ? "" : "\n" + tail))
      let waiting = onExit; onExit = []
      for w in waiting { w() }
    }

    private func write(_ line: String) {
      guard alive, let input else { return }
      try? input.write(contentsOf: Data((line + "\n").utf8))
    }

    /// The running `claude`, for resolving which chat a `clair` call came from.
    var pid: Int32? { alive ? process?.processIdentifier : nil }

    /// ADR-0042: a decision sheet's answer line for this chat: sent now, or after the running turn ends.
    func deliver(_ text: String) -> Bool {
      guard alive else { return false }
      if transcript.running { queued = ((queued.map { $0.text + "\n\n" } ?? "") + text, queued?.images ?? []) } else { send(text, images: []) }
      return true
    }

    func send(_ text: String, images: [ClaudeChat.Image]) {
      if !started { start(resume: false) }
      guard alive else { return }
      transcript.sent(text, images: images.count)
      turnStarted = Date()
      write(ClaudeChat.userMessage(text: text, images: images))
    }

    /// Sends the input box (text, `@` mentions, images) and clears it; during a turn it waits for the turn to end.
    func sendDraft() {
      let text = ClaudeChat.withMentions(ClaudeChat.expandingPastes(draft, pastes).trimmingCharacters(in: .whitespacesAndNewlines), files)
      if transcript.running {
        queued = ((queued.map { $0.text + "\n\n" } ?? "") + text, (queued?.images ?? []) + images)
      } else {
        send(text, images: images)
      }
      draft = ""; images = []; files = []; pastes = [:]
    }

    /// The queued message goes back into the input box, ahead of anything typed since (nothing is lost).
    func unqueue() {
      guard let q = queued else { return }
      queued = nil
      draft = draft.isEmpty ? q.text : q.text + "\n\n" + draft
      images = q.images + images
    }

    /// The only way a permission card is answered besides the process ending: a button in the card (`ClaudeChatView`).
    func answer(_ p: ClaudeChat.Permission, _ answer: ClaudeChat.Answer) {
      guard alive, transcript.pending.contains(p) else { return }
      write(ClaudeChat.response(to: p, answer))
      transcript.decide(p.id, answer == .deny ? .denied : answer == .allow ? .allowed : .allowedAlways)
    }

    func interrupt() {
      guard alive, transcript.running else { return }
      unqueue()
      write(ClaudeChat.interrupt(id: requestID()))
    }

    /// Ends the process (stdin EOF, then SIGTERM if it lingers) and calls `then` once it is gone.
    func stop(then: @escaping @MainActor () -> Void = {}) {
      guard alive, let p = process else { then(); return }
      stopping = true
      onExit.append(then)
      try? input?.close()
      DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if p.isRunning { p.terminate() } }
    }
  }

  /// stdout split into lines. The readability handler is serial per pipe, so one reader at a time touches it.
  private final class Lines: @unchecked Sendable {
    private var data = Data()
    func feed(_ chunk: Data) -> [String] {
      data.append(chunk)
      var lines: [String] = []
      while let nl = data.firstIndex(of: 10) {
        lines.append(String(decoding: data[data.startIndex..<nl], as: UTF8.self))
        data.removeSubrange(data.startIndex...nl)
      }
      return lines
    }
  }

  /// The chats the GUI has running, by tab id. Opened by `agent.chat` (approved like `agent.launch`), closed with their tab.
  @MainActor @Observable final class ClaudeChatHub {
    private(set) var sessions: [String: ClaudeChatSession] = [:]

    /// A resumed or forked chat starts now; a new one waits for its first send.
    @discardableResult func open(_ id: String, cwd: String, resume: Bool, fork: String? = nil) -> ClaudeChatSession {
      if let s = sessions[id] { return s }
      let s = ClaudeChatSession(id: id, cwd: cwd)
      sessions[id] = s
      if resume || fork != nil { s.start(resume: resume, fork: fork) }
      return s
    }

    /// Removes the chat and ends its process; `then` runs when the process is gone.
    func close(_ id: String, then: @escaping @MainActor () -> Void = {}) {
      guard let s = sessions.removeValue(forKey: id) else { then(); return }
      s.stop(then: then)
    }

    /// Running chats by their caller key (`chat:<session>`) → pid.
    var pids: [String: Int32] { Dictionary(uniqueKeysWithValues: sessions.compactMap { id, s in s.pid.map { (WorkbenchState.chatKey(id), $0) } }) }

    /// Some chat waits for a permission answer: the same 入力待ち the board shows for terminal agents.
    var waiting: Bool { sessions.values.contains { !$0.transcript.pending.isEmpty } }
  }

  /// What Return does in the chat input. While the IME has marked text, Return only commits it.
  enum ChatReturnKey {
    enum Action { case commit, send, newline }
    static func action(hasMarkedText: Bool, shift: Bool) -> Action { hasMarkedText ? .commit : shift ? .newline : .send }
  }

  /// An image on the pasteboard as a content block: PNG and JPEG as they are, TIFF (what screenshots and most apps put
  /// there) converted to PNG. nil when there is no image, or when text is on the pasteboard too (a normal text paste).
  enum ChatImage {
    /// The file URLs on the pasteboard (a Finder copy), if any.
    static func files(_ pb: NSPasteboard) -> [URL] {
      pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    /// An image file as a content block (PNG / JPEG / GIF / WebP as they are, anything else NSImage reads as PNG);
    /// nil for a file that is not an image, which is then mentioned by path instead.
    static func from(_ url: URL) -> ClaudeChat.Image? {
      let types = ["png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif", "webp": "image/webp"]
      let ext = url.pathExtension.lowercased()
      if let type = types[ext], let d = try? Data(contentsOf: url) { return ClaudeChat.Image(mediaType: type, base64: d.base64EncodedString()) }
      guard ["tif", "tiff", "heic", "bmp"].contains(ext), let d = try? Data(contentsOf: url),
        let png = NSBitmapImageRep(data: d)?.representation(using: .png, properties: [:]) else { return nil }
      return ClaudeChat.Image(mediaType: "image/png", base64: png.base64EncodedString())
    }

    static func from(_ pb: NSPasteboard) -> ClaudeChat.Image? {
      guard pb.string(forType: .string) == nil else { return nil }
      if let d = pb.data(forType: .png) { return ClaudeChat.Image(mediaType: "image/png", base64: d.base64EncodedString()) }
      if let d = pb.data(forType: NSPasteboard.PasteboardType("public.jpeg")) { return ClaudeChat.Image(mediaType: "image/jpeg", base64: d.base64EncodedString()) }
      if let d = pb.data(forType: .tiff), let png = NSBitmapImageRep(data: d)?.representation(using: .png, properties: [:]) {
        return ClaudeChat.Image(mediaType: "image/png", base64: png.base64EncodedString())
      }
      return nil
    }
  }
#endif
