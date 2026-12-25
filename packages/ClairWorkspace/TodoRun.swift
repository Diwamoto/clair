import Foundation

extension WorkbenchState {
  /// Where a card without a Project (`none`) starts its agent, and a chat set to 「Project なし」 (ADR-0036).
  public static var workdir: String { URL.homeDirectory.appending(path: "Projects").path }

  /// #82: the card agent's first message. The third line is the card's fixed identity (`cardAgent`).
  /// ADR-0044: what a Project's Mate keeps between requests, `~/.clair/mate/<Project>.md`.
  public static func mateNotes(_ project: String, home: URL = .homeDirectory) -> String {
    home.appending(path: ".clair/mate/\(project.replacingOccurrences(of: "/", with: "-")).md").path
  }

  /// `busy`: another request of the same Project is running, so this one works in its own worktree.
  static func cardPrompt(_ t: ClairTodo, body: String, busy: Bool = false, specialist: Mate.Specialist? = nil) -> String {
    let dir = (t.path as NSString).deletingPathExtension
    let notes = t.project.flatMap { $0 == ClairTodo.noProject ? nil : mateNotes($0) }
    return [
      "あなたは Clair の看板のカード1枚の担当(部下)で、ユーザーは上司です。skill `\(ClairCardSkill.name)` に従い、着手前の確認から自己レビュー・commit まで自律的に最後まで進めてください。branch・PR・push は上司に頼まれたときだけです。", "",
      "カード: \(t.path)", "成果物の置き場: \(dir)/", "", "# \(t.title)", body, "",
      "ユーザーに確認したいことは文章で聞かず `clair ask post card=\(t.path) questions='<JSON>' --compact` の判断シートで聞き、ターンを終えて回答を待ってください。",
      "上司の意図を満たしたら `clair todo update path=\(t.path) result=ok|failed note=\"<結果>\" checked=\"<確認>\" output=\"<成果物>\" pending=\"<未了>\" [pr=<URL>] --compact` で skill の 4 行の完了報告を出し、ペインにも同じ 4 行だけを書いてください。",
      "ペインの返答は 1 つ 140 字を目安にし、Markdown の装飾(見出し・箇条書き・コードブロック・表)を 1 つ使うごとに 50 字ずつ増やしてかまいません(上司は Clair でスレッドとして読みます。目安なので超えてもよいですが、なるべく収めてください)。超える説明・調査結果・一覧はカードのフォルダにファイルで置き、返答には要点とパスだけを書いてください。",
      specialist.map { "あなたは専任の Mate「\($0.name)」です。依頼はすべて skill `\($0.skill)` の仕事として受け、最初にその skill を読み込んで、それに従って進めてください。" },
      notes.map { "この Mate のメモ \($0) があれば最初に読み、完了したら次の依頼で役立つこと(決まりごと・上司の好み)だけを 1〜3 行追記してください。" },
      "ほかの Mate の依頼の会話を見たいときは `clair todo list --compact` でカードを探し、その path で `clair mate thread path=<path> --compact` を実行してください(発言だけを返します)。",
      busy ? "同じ Project で別の依頼が動いています。リポジトリを変えるなら `git worktree add` で自分の worktree を作ってそこで作業し、`clair todo update path=\(t.path) worktree=<パス> --compact` で記録してください。" : nil,
    ].compactMap { $0 }.joined(separator: "\n")
  }

  /// `key` is a live pane `todo.run` started for the card at `path`. Older cards' agents carry the card only in
  /// their opening's fixed third line, never in a substring a card body could forge.
  /// The agent pane a card's archive ends: the card's own agent while its pane is still open.
  public func archivedAgent(path: String, text: String? = nil) -> String? {
    guard let text = text ?? (try? String(contentsOfFile: path, encoding: .utf8)),
          let key = ClairTodo.parse(path: path, text: text).agent, terminal(key) != nil, cardAgent(key, path: path) else { return nil }
    return key
  }

  func cardAgent(_ key: String, path: String) -> Bool {
    if attachedCards[key] == path, terminal(key) != nil || chat(key) != nil { return true }  // ADR-0042: `todo.attach`
    guard let t = terminal(key) else { return false }
    guard let l = launches[t.pane] else { return false }
    if l.card == path { return true }
    return l.opening?.split(separator: "\n", omittingEmptySubsequences: false).dropFirst(2).first == "カード: \(path)"
  }

  /// The open Project the terminal or chat `key` is in: whose card a caller makes when it names none.
  func callerProject(_ key: String?) -> String? {
    guard let pane = key.flatMap({ terminal($0) ?? chat($0) }) else { return nil }
    return projects.first { $0.name == pane.project && $0.origin == nil }?.name
  }

  /// #82: starts the card's one agent: interactive `claude` in the card's Project (no worktree), resuming the card's
  /// conversation when it has one. A card whose agent still runs keeps it (`agentOpen`); one that exited is replaced.
  mutating func runTodo(
    path: String, message: String? = nil, model: String? = nil, effort: String? = nil, home: URL = .homeDirectory
  ) throws(CommandError) {
    guard ClairTodo.isTodoFile(path, home: home), let text = try? String(contentsOfFile: path, encoding: .utf8) else {
      throw CommandError(.preconditionFailed, "no TODO file \(path) in ~/.clair/todo")
    }
    var t = ClairTodo.parse(path: path, text: text)
    if let key = t.agent, cardAgent(key, path: path), let pane = terminal(key) {
      let exited = agentSessions.first { $0.project == pane.project && $0.pane == pane.pane }?.status.isExited ?? true
      guard exited else { throw CommandError(.preconditionFailed, "agentOpen: the card's agent \(key) is still open") }
      closeTerminal(key)
    }
    guard let name = t.project else { throw CommandError(.preconditionFailed, "needsProject: the card has no project; set one with todo.update project=") }
    let known = projects  // a launch that fails its preflight must not leave a Project it opened
    let launchProject: WorkbenchProject
    let specialist = Mate.Specialist.of(name, home: home)
    if name.hasPrefix(Mate.Specialist.prefix), specialist == nil {
      throw CommandError(.preconditionFailed, "no specialist \(name): write ~/.clair/specialists/\(name.dropFirst()).md with skill:")
    }
    if name == ClairTodo.noProject || specialist != nil {
      let path = specialist?.dir ?? Self.workdir
      guard let dir = WorkbenchProject.normalized(path) else { throw CommandError(.preconditionFailed, "\(path) is not a folder") }
      launchProject = addProject(WorkbenchProject(name: URL(fileURLWithPath: dir).lastPathComponent, path: dir))
    } else {
      // The person's request to the Mate of a folder in ~/Projects puts that folder on the list (`todo.run` is not for agents).
      // Only a first request: one begun elsewhere must not go on in another folder of the same name.
      let first = t.agent == nil && t.session == nil
      guard let p = projects.first(where: { $0.origin == nil && ($0.name == name || $0.path == name) })
        ?? (first ? WorkbenchProject.offered(in: home.appending(path: "Projects").path, besides: projects).first(where: { $0.name == name }) : nil)
      else { throw CommandError(.preconditionFailed, "no project \(name)") }
      launchProject = addProject(p)
      used(launchProject.name)
    }
    var input: CommandInput = ["project": .string(launchProject.name), "profile": .string("claude")]
    if let model { input["model"] = .string(model) }
    if let effort { input["effort"] = .string(effort) }
    if let session = t.session, AgentProfile.isSessionID(session) {
      input["resume"] = .string(session)
      if let message, !message.isEmpty { input["opening"] = .string(message) }
    } else {
      let busy = launches.contains { pane, l in
        // A finished request keeps its agent until it is archived (2026-12-22), but no longer works in the repository.
        guard let card = l.card, card != path, self.home(ofPane: pane)?.path == launchProject.path, let s = agentSessions.first(where: { $0.project == launchProject.name && $0.pane == pane }), !s.status.isExited,
              let text = try? String(contentsOfFile: card, encoding: .utf8) else { return false }
        // One the owner called done may still be at it.
        return agentReports[s.id]?.state == .working || cardState(ClairTodo.parse(path: card, text: text), session: s, sheet: DecisionSheet.load(card: card)?.state == .pending) != .done
      }
      input["opening"] = .string(Self.cardPrompt(t, body: ClairTodo.split(text).body.trimmingCharacters(in: .whitespacesAndNewlines), busy: busy, specialist: specialist))
    }
    if case .failure(let e) = CommandRegistry.workbench.preflight("agent.launch", input, self) { projects = known; throw e }
    let before = (tree: tree, closed: panesClosed)
    let result = CommandRegistry.workbench.execute("agent.launch", input, confirmed: true, state: &self)
    guard case .success(.pane(let pane)) = result else {
      projects = known
      if case .failure(let e) = result { throw e }
      throw CommandError(.preconditionFailed, "agent.launch did not open a pane")
    }
    // A Mate's agent runs in the background, with no pane or tab (owner, 2026-12-23): the panes stay as they were before
    // agent.launch split one. 「ターミナルで開く」 (`pane.focus`) shows it.
    (tree, panesClosed) = before
    let id = tree.addBackground()
    assert(id == pane, "agent.launch takes the tree's next id")
    launches[id]?.card = path
    if t.agent == nil { t.later = nil }  // a TODO begun is no longer put aside, and ages into 過去 once done like any request
    t.agent = terminalKey(pane: pane)
    t.done = false  // the owner's 完了 ends with their next words
    // A done request called back (its agent had exited) keeps its report: its `working` reads 作業中 meanwhile.
    if !(input["resume"] != nil && t.result == "ok") {
      t.result = nil; t.note = nil; t.doneAt = nil; t.checked = nil; t.output = nil; t.pending = nil; t.ci = nil
    }
    do { try t.save() } catch { throw CommandError(.preconditionFailed, error.localizedDescription) }
  }
}
