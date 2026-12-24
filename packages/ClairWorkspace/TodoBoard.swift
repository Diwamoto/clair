import Foundation

/// One card of the all-Project board, derived from a TODO and its agent's live pane (#82: one card, one agent).
public struct TodoBoardCard: Equatable, Sendable {
  /// `idle`: no agent yet (Inbox). `blocked`: the agent waits on the owner (a decision sheet or a prompt). `done` / `failed`:
  /// the agent's `result` (an abnormal exit is `failed`). `unreported`: the agent stopped, or its pane is gone, without a result.
  public enum State: String, Sendable { case idle, running, blocked, done, failed, unreported }
  /// The board's columns, in order: each is a state (failed and unreported share 未完了).
  public static let columns = ["inbox", "running", "blocked", "done", "failed"]
  public let todo: ClairTodo
  /// The Project the card belongs to: the agent pane's, else the `project:` key (name or path).
  public let project: String?
  /// The agent pane, when it is still open.
  public let pane: Int?
  public let state: State
  public var note: String? { todo.note }
  /// When a done card finished: its `doneAt`, else the file's mtime.
  public var doneAt: Date? = nil
  public var body = ""
  /// Existing files the card's agent left in `~/.clair/todo/<name>/` that search reads.
  public var artifacts: [String] = []

  /// The card folder's notes (research / plan / review / decisions first), then every other file the agent left there —
  /// pages, pictures, notes, and material like a query to run (owner, 2026-12-16) — but not the sheet (`ask.json`), the
  /// owner's pasted `image-N` or hidden files; then `output` when it names a file elsewhere.
  public static func artifacts(folder: String, output: String?) -> [String] {
    let fixed = ["research.md", "plan.md", "review.md", "decisions.md"]
    let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted()
    func isFile(_ p: String) -> Bool { var dir: ObjCBool = false; return FileManager.default.fileExists(atPath: p, isDirectory: &dir) && !dir.boolValue }
    var files = fixed.filter(names.contains) + names.filter {
      !fixed.contains($0) && $0 != "ask.json" && !$0.hasPrefix("image-") && !$0.hasPrefix(".")
    }
    files = files.map { "\(folder)/\($0)" }.filter(isFile)
    if let o = output?.trimmingCharacters(in: .whitespaces), o.hasPrefix("/"), !files.contains(o), isFile(o) { files.append(o) }
    return files
  }
  /// Questions on the card's unanswered decision sheet (ADR-0030); the card waits on the owner while this is > 0.
  public var asking = 0

  public var column: String {
    switch state {
    case .idle: "inbox"
    case .running: "running"
    case .blocked: "blocked"
    case .done: "done"
    case .failed, .unreported: "failed"
    }
  }

  /// Cards containing every word of `query` in the title, body, the card folder's notes, note, branch or PR URL.
  public static func search(_ cards: [TodoBoardCard], _ query: String) -> [TodoBoardCard] {
    let words = query.lowercased().split(whereSeparator: \.isWhitespace)
    guard !words.isEmpty else { return cards }
    return cards.filter { c in
      let text = [c.todo.title, c.body, c.todo.note ?? "", c.todo.branch ?? "", c.todo.pr ?? ""].joined(separator: "\n").lowercased()
      return words.allSatisfy { w in text.contains(w) || c.artifacts.contains { artifactText($0).contains(w) } }
    }
  }

  /// An artifact's lowercased text, read once per modification (a picture or other non-UTF-8 file reads as "").
  // ponytail: one stat per artifact per search and every artifact's text kept for the app's life; index on disk if
  // card folders grow to many megabytes.
  static func artifactText(_ path: String) -> String {
    let at = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    artifactLock.lock(); defer { artifactLock.unlock() }
    if let hit = artifactCache[path], hit.at == at { return hit.text }
    let text = ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").lowercased()
    artifactCache[path] = (at, text)
    return text
  }
  private static let artifactLock = NSLock()
  nonisolated(unsafe) private static var artifactCache: [String: (at: Date?, text: String)] = [:]
}

/// What a board card reads from disk for its TODO: the open decision sheet, the card folder, the body, when it finished.
public struct TodoCardFiles: Sendable {
  /// Questions on the card's unanswered decision sheet (ADR-0041: only what waits on the owner).
  public var asking = 0
  public var artifacts: [String] = []
  public var body = ""
  /// The TODO's `doneAt`, else the file's mtime.
  public var doneAt: Date?

  public static func read(_ t: ClairTodo) -> TodoCardFiles {
    let sheet = DecisionSheet.load(card: t.path).flatMap { $0.state == .pending && $0.owed > 0 ? $0 : nil }
    let text = (try? String(contentsOfFile: t.path, encoding: .utf8)) ?? ""
    return TodoCardFiles(
      asking: sheet?.owed ?? 0,
      artifacts: TodoBoardCard.artifacts(folder: (t.path as NSString).deletingPathExtension, output: t.output),
      body: ClairTodo.split(text).body.trimmingCharacters(in: .whitespacesAndNewlines),
      doneAt: t.doneAt.flatMap { ISO8601DateFormatter().date(from: $0) }
        ?? (try? FileManager.default.attributesOfItem(atPath: t.path)[.modificationDate]) as? Date)
  }
}

extension WorkbenchState {
  /// Days a done card stays in its column (`board.doneDays`).
  var doneDays: Int { Int(choices["board.doneDays"] ?? "") ?? 7 }

  /// A card's state from its file and its agent's pane. A checked-off TODO or an `ok` is done; an open decision sheet
  /// waits on the owner whatever the pane does.
  func cardState(_ t: ClairTodo, session: AgentSession?, sheet: Bool) -> TodoBoardCard.State {
    // The owner's 「完了にする」 ends it at once, whatever its agent still does or asks (owner, 2026-12-22); asking it for more
    // takes that back (`sendToMate`, `runTodo`).
    if t.done { return .done }
    // An open sheet waits on the owner even on a reported card: a Mate asked again in a resumed thread (owner, 2026-12-17).
    if sheet { return .blocked }
    // A finished thread the owner asked more of (its conversation resumed) is working again: the agent's own `working`
    // report beats the old `ok`. An unreported `.running` does not count, or every restored done card would read 作業中.
    if t.result == "ok", let s = session, agentReports[NotificationLog.paneKey(s.project, s.pane)]?.state == .working { return .running }
    if t.result == "ok" { return .done }
    if t.result == "failed" { return .failed }
    guard t.agent != nil else { return .idle }
    switch session?.status {
    case .running?: return .running
    case .blocked?, .attention?: return .blocked
    case .exited(let code)?: return (code ?? 0) == 0 ? .unreported : .failed
    case .done?, .idle?, nil: return .unreported
    }
  }

  /// The Mate request in this pane is 完了 and its turn over: the Mate list already says so, and Clair itself does not
  /// announce it (owner, 2026-12-24). A question, a failure or a stop without a report is not finished.
  public func mateFinished(in project: String, pane: Int) -> Bool {
    guard agentReports[NotificationLog.paneKey(project, pane)]?.state == .done, let card = agentLaunch(in: project, pane: pane)?.card,
          let text = try? String(contentsOfFile: card, encoding: .utf8) else { return false }
    let t = ClairTodo.parse(path: card, text: text)
    return t.mate && cardState(t, session: nil, sheet: TodoCardFiles.read(t).asking > 0) == .done
  }

  /// Every TODO as a card. Done cards older than `board.doneDays` go to `archived`, unless they were put aside
  /// (「後で見る」): waiting on someone can take longer. Inbox is priority, then due.
  /// `files` reads what the card keeps on disk; the app passes a cache, as the board is rebuilt on every render.
  public func board(
    _ todos: [ClairTodo], files: (ClairTodo) -> TodoCardFiles = TodoCardFiles.read, now: Date = .now
  ) -> (cards: [TodoBoardCard], archived: [TodoBoardCard]) {
    let sessions = agentSessions
    let all = todos.map { t -> TodoBoardCard in
      let live = t.agent.flatMap { cardAgent($0, path: t.path) ? terminal($0) : nil }  // a forged agent= shows no pane
      let session = live.flatMap { l in sessions.first { $0.project == l.project && $0.pane == l.pane } }
      let named = t.project.flatMap { p in projects.first { $0.name == p || $0.path == p }?.name }
      let f = files(t)
      let state = cardState(t, session: session, sheet: f.asking > 0)
      return TodoBoardCard(
        todo: t, project: live?.project ?? named ?? t.project, pane: live?.pane, state: state,
        doneAt: state == .done ? f.doneAt : nil, body: f.body, artifacts: f.artifacts, asking: f.asking)
    }
    let cutoff = now.addingTimeInterval(-Double(doneDays) * 86400)
    func old(_ c: TodoBoardCard) -> Bool { c.state == .done && c.todo.later == nil && (c.doneAt ?? .distantPast) < cutoff }
    let order = TodoBoardCard.columns
    let kept = all.filter { !old($0) }.enumerated().sorted { a, b in
      func key(_ c: TodoBoardCard, _ i: Int) -> [String] {
        let inbox = c.column == "inbox"
        return [String(order.firstIndex(of: c.column) ?? 0), inbox ? String(c.todo.priority) : "", inbox ? c.todo.due ?? "~" : "", String(format: "%09d", i)]
      }
      return key(a.element, a.offset).lexicographicallyPrecedes(key(b.element, b.offset))
    }.map(\.element)
    return (kept, all.filter(old))
  }
}
