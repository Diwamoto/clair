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
    let cwd: String
    var transcript = ClaudeChat.Transcript()
    var alive = false
    /// The id Claude Code reports; the tab id until it does.
    var sessionID: String { transcript.session ?? id }
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var input: FileHandle?
    @ObservationIgnored private var stopping = false
    @ObservationIgnored private var onExit: [@MainActor () -> Void] = []
    @ObservationIgnored private var stderrTail = ""

    init(id: String, cwd: String) { self.id = id; self.cwd = cwd }

    /// Spawns the user's own `claude` through their login shell, as a terminal agent is, so PATH matches their terminal.
    /// Nothing but the fixed flags and a validated session id reaches the shell line.
    /// ponytail: Clair's IDE variables (`CLAUDE_CODE_SSE_PORT`…) are not passed: a second, diff-tab path to approve an edit
    /// beside the card is not wanted, and selection context is not part of this slice.
    func start(resume: Bool, fork: String? = nil) {
      guard process == nil, AgentProfile.isSessionID(id), fork.map(AgentProfile.isSessionID) ?? true else { return }
      signal(SIGPIPE, SIG_IGN)  // a write to a process that just exited must not kill Clair
      let p = Process(), stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
      p.executableURL = URL(fileURLWithPath: "/bin/zsh")
      p.arguments = ["-l", "-i", "-c", "exec claude " + ClaudeChat.arguments(session: id, resume: resume, fork: fork).joined(separator: " ")]
      p.currentDirectoryURL = URL(fileURLWithPath: cwd)
      p.standardInput = stdin; p.standardOutput = stdout; p.standardError = stderr
      let buffer = Lines()
      stdout.fileHandleForReading.readabilityHandler = { [weak self] h in
        let data = h.availableData
        if data.isEmpty { h.readabilityHandler = nil; return }
        let lines = buffer.feed(data)
        // DispatchQueue.main keeps stdout order (a Task per chunk would not promise it).
        DispatchQueue.main.async { MainActor.assumeIsolated { for l in lines { self?.transcript.apply(ClaudeChat.decode(l)) } } }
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

    private func exited(_ code: Int32) {
      alive = false; process = nil; input = nil
      let tail = stderrTail.trimmingCharacters(in: .whitespacesAndNewlines)
      transcript.ended(stopping ? nil : tr("Claude Code が終了しました (%@)", String(code)) + (tail.isEmpty ? "" : "\n" + tail))
      let waiting = onExit; onExit = []
      for w in waiting { w() }
    }

    private func write(_ line: String) {
      guard alive, let input else { return }
      try? input.write(contentsOf: Data((line + "\n").utf8))
    }

    func send(_ text: String, images: [ClaudeChat.Image]) {
      guard alive else { return }
      transcript.sent(text, images: images.count)
      write(ClaudeChat.userMessage(text: text, images: images))
    }

    /// The only way a permission card is answered besides the process ending: a button in the card (`ClaudeChatView`).
    func answer(_ p: ClaudeChat.Permission, _ answer: ClaudeChat.Answer) {
      guard alive, transcript.pending.contains(p) else { return }
      write(ClaudeChat.response(to: p, answer))
      transcript.decide(p.id, answer == .deny ? .denied : answer == .allow ? .allowed : .allowedAlways)
    }

    func interrupt() {
      guard alive, transcript.running else { return }
      write(ClaudeChat.interrupt(id: "clair-" + UUID().uuidString.lowercased()))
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

    @discardableResult func open(_ id: String, cwd: String, resume: Bool, fork: String? = nil) -> ClaudeChatSession {
      if let s = sessions[id] { return s }
      let s = ClaudeChatSession(id: id, cwd: cwd)
      sessions[id] = s
      s.start(resume: resume, fork: fork)
      return s
    }

    /// Removes the chat and ends its process; `then` runs when the process is gone.
    func close(_ id: String, then: @escaping @MainActor () -> Void = {}) {
      guard let s = sessions.removeValue(forKey: id) else { then(); return }
      s.stop(then: then)
    }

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
