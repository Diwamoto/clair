import Foundation
import Testing

@testable import ClairWorkspace

/// #82: one card, one agent.
@Suite(.serialized) struct TodoRunTests {
  private static func home() throws -> URL {
    let home = URL.temporaryDirectory.appending(path: "clair-run-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: ClairTodo.dir(home: home), withIntermediateDirectories: true)
    return home
  }

  private static func card(_ home: URL, _ title: String, project: String? = nil) throws -> String {
    let path = ClairTodo.newPath(title: title, home: home)
    try ClairTodo(path: path, title: title).with { $0.project = project }.save(appendBody: "body of \(title)")
    return path
  }

  private static func read(_ path: String) throws -> ClairTodo {
    ClairTodo.parse(path: path, text: try String(contentsOfFile: path, encoding: .utf8))
  }

  private static func state(_ home: URL) throws -> WorkbenchState {
    let dir = home.appending(path: "repo")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var s = WorkbenchState()
    s.projects = [WorkbenchProject(name: "p", path: WorkbenchProject.normalized(dir.path)!)]
    s.project = "p"
    return s
  }

  private static func launch(_ s: WorkbenchState, _ key: String) -> AgentLaunch? {
    s.terminal(key).flatMap { s.launches[$0.pane] }
  }

  @Test func needsAProjectFirst() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let path = try Self.card(home, "no project")
    do { try s.runTodo(path: path, home: home); Issue.record("ran without a project") }
    catch { #expect(error.message.contains("needsProject")) }
    #expect(try Self.read(path).agent == nil)
  }

  /// ADR-0046: asking the Mate of a folder in ~/Projects puts it on the list; what is chosen on the left stays.
  @Test func aFolderOfProjectsIsAddedByItsFirstRequest() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    try FileManager.default.createDirectory(at: home.appending(path: "Projects/new"), withIntermediateDirectories: true)
    let path = try Self.card(home, "first", project: "new")
    try s.runTodo(path: path, home: home)
    #expect(s.projects.map(\.name) == ["p", "new"])
    #expect(s.project == "p")
    let key = try #require(try Self.read(path).agent)
    #expect(s.terminal(key)?.project == "new")
    let unknown = try Self.card(home, "no such folder", project: "nowhere")
    #expect(throws: CommandError.self) { try s.runTodo(path: unknown, home: home) }
    // One begun in a folder since taken off the list does not go on in this one of the same name.
    try FileManager.default.createDirectory(at: home.appending(path: "Projects/api"), withIntermediateDirectories: true)
    let begun = try Self.card(home, "begun elsewhere", project: "api")
    try Self.read(begun).with { $0.session = UUID().uuidString.lowercased() }.save()
    #expect(throws: CommandError.self) { try s.runTodo(path: begun, home: home) }
  }

  /// A specialist (owner, 2026-12-17): its request starts in its own `dir`, on its skill; an unknown one does not start.
  @Test func specialistRunsInItsDirOnItsSkill() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let work = home.appending(path: "life")
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: Mate.Specialist.folder(home: home), withIntermediateDirectories: true)
    try "---\nskill: /nippou\ndir: \(work.path)\n---\n日報係\n".write(
      to: Mate.Specialist.folder(home: home).appending(path: "Scribe.md"), atomically: true, encoding: .utf8)
    try "no front matter".write(to: Mate.Specialist.folder(home: home).appending(path: "Nobody.md"), atomically: true, encoding: .utf8)
    #expect(Mate.Specialist.all(home: home).map(\.key) == ["@Scribe"], "a file without skill: is not a specialist")
    #expect(Mate.name("@Scribe") == "Scribe")
    let path = try Self.card(home, "今日の日報", project: "@Scribe")
    try s.runTodo(path: path, home: home)
    let key = try #require(try Self.read(path).agent)
    let l = try #require(Self.launch(s, key))
    #expect(l.cwd == WorkbenchProject.normalized(work.path))
    #expect(l.opening?.contains("skill `nippou`") == true && l.opening?.contains("専任の Mate「Scribe」") == true)
    let gone = try Self.card(home, "誰?", project: "@Ghost")
    do { try s.runTodo(path: gone, home: home); Issue.record("ran an unknown specialist") }
    catch { #expect(error.message.contains("no specialist @Ghost")) }
  }

  @Test func runStartsOneAgentThatOwnsTheCard() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let path = try Self.card(home, "fix thing", project: "p")
    try Self.read(path).with { $0.result = "failed"; $0.note = "old" }.save()
    try s.runTodo(path: path, home: home)
    let t = try Self.read(path)
    let key = try #require(t.agent)
    #expect(t.result == nil && t.note == nil, "a run starts the card over")
    let l = try #require(Self.launch(s, key))
    #expect(l.card == path && l.profile == "claude" && l.resume == nil)
    #expect(l.opening?.contains("カード: \(path)") == true && l.opening?.contains(ClairCardSkill.name) == true)
    #expect(l.opening?.contains("PR まで") == false && ClairHarness.markdown.contains("PR を上げる") == false, "PR only when asked")
    #expect(s.cardAgent(key, path: path) && !s.cardAgent(key, path: "/other.md"))
    #expect(l.cwd == s.projects[0].path, "in the Project itself, no worktree")
  }

  /// 2026-12-16 owner request: the Mate box's model and effort reach `claude`, on a fresh run and on a resumed one.
  @Test func modelAndEffortGoOnTheCommand() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let path = try Self.card(home, "pick", project: "p")
    try s.runTodo(path: path, model: "sonnet", effort: "high", home: home)
    let key = try #require(try Self.read(path).agent)
    let l = try #require(Self.launch(s, key))
    #expect(l.command.hasPrefix("claude --model 'sonnet' --effort 'high' "), "\(l.command)")
    var r = AgentLaunch(profile: "claude", cwd: "/tmp", resume: "0b8f6f2e-6a4b-4c57-9a3e-2f1d2c3b4a59", opening: "more")
    r.model = "opus"; r.effort = "low"
    #expect(r.command == "claude --resume 0b8f6f2e-6a4b-4c57-9a3e-2f1d2c3b4a59 --model 'opus' --effort 'low' 'more'")
    let bad = try Self.card(home, "bad", project: "p")
    do { try s.runTodo(path: bad, effort: "huge", home: home); Issue.record("an unknown effort ran") } catch {}
  }

  /// 2026-12-24: the owner's first words start a TODO that waited in 「後で見る」, and it moves to the list for good.
  @Test func aTodoLeavesLaterOnceItsMateStarts() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let path = try Self.card(home, "later", project: "p")
    try ClairTodo.forLater(path: path, title: "later", project: "p").save(appendBody: "領収書も")
    func aside() throws -> Date? { Mate.aside(TodoBoardCard(todo: try Self.read(path), project: "p", pane: nil, state: .idle), moved: nil) }
    #expect(try aside() != nil)
    try s.runTodo(path: path, message: "領収書も", home: home)
    let t = try Self.read(path)
    let key = try #require(t.agent)
    let pane = try #require(s.terminal(key))
    let opening = try #require(s.launches[pane.pane]?.opening)
    #expect(opening.contains("領収書も"))
    #expect(t.mate && t.later == nil)
    #expect(try aside() == nil)
  }

  @Test func archivingEndsTheCardsAgent() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let path = try Self.card(home, "archive me", project: "p")
    #expect(s.archivedAgent(path: path) == nil, "no agent yet")
    try s.runTodo(path: path, home: home)
    let key = try #require(try Self.read(path).agent)
    #expect(s.archivedAgent(path: path) == key)
    s.closeTerminal(key)
    #expect(s.terminal(key) == nil && s.archivedAgent(path: path) == nil, "its pane is gone")
  }

  /// 2026-12-22: a done Mate stays until it is archived, without sending the Project's next request to a worktree; one
  /// whose Claude Code ended is called back with its report kept.
  @Test func aDoneMateStaysAndComesBackDone() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let path = try Self.card(home, "mate", project: "p")
    try Self.read(path).with { $0.mate = true }.save()
    try s.runTodo(path: path, home: home)
    let key = try #require(try Self.read(path).agent)
    let t = try #require(s.terminal(key))
    try Self.read(path).with { $0.result = "ok"; $0.session = "0b8f6f2e-6a4b-4c57-9a3e-2f1d2c3b4a59" }.save()
    s.agentReports[NotificationLog.paneKey(t.project, t.pane)] = AgentReport(state: .done)
    func nextOpening(_ title: String) throws -> String {
      let next = try Self.card(home, title, project: "p")
      try s.runTodo(path: next, home: home)
      let nextKey = try #require(s.archivedAgent(path: next))
      let n = try #require(s.terminal(nextKey))
      let opening = try #require(s.launches[n.pane]?.opening)
      s.closeTerminal(nextKey)
      return opening
    }
    #expect(try !nextOpening("while done").contains("git worktree add"))
    s.agentReports[NotificationLog.paneKey(t.project, t.pane)] = AgentReport(state: .working)
    #expect(try nextOpening("while asked more").contains("git worktree add"))
    #expect(s.archivedAgent(path: path) == key, "still open: only archiving ends it")
    s.closeTerminal(key)
    try s.runTodo(path: path, message: "もう少し", home: home)
    #expect(try Self.read(path).result == "ok", "a follow-up keeps the done report")
  }

  @Test func aCardWithAConversationResumesIt() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let path = try Self.card(home, "again", project: "p")
    let session = "0b8f6f2e-6a4b-4c57-9a3e-2f1d2c3b4a59"
    try Self.read(path).with { $0.session = session; $0.result = "ok" }.save()
    try s.runTodo(path: path, home: home)
    let key = try #require(try Self.read(path).agent)
    let l = try #require(Self.launch(s, key))
    #expect(l.resume == session && l.opening == nil && l.card == path)
  }

  @Test func aFollowUpGoesWithTheResumedConversation() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let path = try Self.card(home, "more", project: "p")
    let session = "0b8f6f2e-6a4b-4c57-9a3e-2f1d2c3b4a59"
    try Self.read(path).with { $0.session = session; $0.result = "ok" }.save()
    try s.runTodo(path: path, message: "続けて: テストも足して", home: home)
    let key = try #require(try Self.read(path).agent)
    let l = try #require(Self.launch(s, key))
    #expect(l.followUp == "続けて: テストも足して" && l.opening == nil)
    #expect(l.command.hasPrefix("claude --resume \(session) '続けて: テストも足して'"))
  }

  /// ADR-0044: the Project's notes in every opening; a second request running in the same Project gets a worktree.
  @Test func aSecondRequestInTheProjectWorksInAWorktree() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let first = try Self.card(home, "first", project: "p"), second = try Self.card(home, "second", project: "p")
    try s.runTodo(path: first, home: home)
    let keyA = try #require(try Self.read(first).agent)
    let a = try #require(Self.launch(s, keyA)?.opening)
    #expect(a.contains(WorkbenchState.mateNotes("p")) && !a.contains("git worktree add"))
    try s.runTodo(path: second, home: home)
    let keyB = try #require(try Self.read(second).agent)
    let b = try #require(Self.launch(s, keyB)?.opening)
    #expect(b.contains("git worktree add"))
  }

  /// 2026-12-23: a Mate's agent runs in the background: no pane, no tab, and the panes stay as they were.
  @Test func aCardAgentRunsInTheBackground() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    s.tree.splitFocused(.horizontal, kind: .graph)
    s.tree.toggleMaximize()
    let before = s.tree, tabs = s.titlebarTabs
    let path = try Self.card(home, "first", project: "p")
    try s.runTodo(path: path, home: home)
    let key = try #require(try Self.read(path).agent), pane = try #require(s.terminal(key)).pane
    #expect(s.tree.root == before.root && s.tree.focused == before.focused && s.tree.maximized == before.maximized && s.titlebarTabs == tabs)
    #expect(s.isHidden(pane) && s.agentSessions.contains { $0.pane == pane } && s.terminalList.map(\.key) == [key])
    let next = s.tree.split(s.tree.focused, .vertical, kind: .editor)
    #expect(next != pane, "a new pane never takes its id")
    // What it launches stays there with it.
    let r = CommandRegistry.workbench
    try r.execute("agent.launch", ["profile": .string("claude"), "prompt": .string("look"), "parent": .string(key)], confirmed: true, state: &s).get()
    let child = try #require(s.agentSessions.first { $0.pane != pane })
    #expect(s.isHidden(child.pane))
    s.closeTerminal(key)
    #expect(s.terminal(key) == nil && s.launches[pane] == nil && s.terminal(WorkbenchState.terminalKey(s.projects[0].path, child.pane)) != nil)
  }

  /// 「ターミナルで開く」 shows it among the panes without adding a column; ⌘W puts it back, its agent still running.
  @Test func theOwnerOpensAMatesTerminalAndPutsItBack() throws {
    let home = try Self.home(), r = CommandRegistry.workbench
    var s = try Self.state(home)
    let editor = s.tree.focused
    s.tree.splitFocused(.horizontal, kind: .graph)
    let before = s.tree
    let path = try Self.card(home, "first", project: "p")
    try s.runTodo(path: path, home: home)
    let key = try #require(try Self.read(path).agent), pane = try #require(s.terminal(key)).pane
    try r.execute("pane.focus", ["id": .int(pane)], state: &s).get()
    #expect(s.tree.focused == pane && s.tree.stack(of: pane) == [editor, pane] && s.titlebarTabs.contains(.terminal(pane)))
    #expect(!s.isHidden(pane) && s.closesToBackground(pane))
    // Kept open across a restart, still a background terminal.
    #expect(try JSONDecoder().decode(WorkspaceLayout.self, from: JSONEncoder().encode(s.layout)).tree == s.tree)
    try r.execute("pane.close", state: &s).get()
    #expect(s.isHidden(pane) && s.tree.root == before.root && s.launches[pane]?.card == path && s.closedTabs.isEmpty)
    #expect(s.cardAgent(key, path: path), "the card keeps its agent")
    // With only another pane open it opens on that one; once its agent ended, closing it closes it.
    s.tree.close(editor)
    try r.execute("pane.focus", ["id": .int(pane)], state: &s).get()
    #expect(s.tree.leaves.map(\.kind) == [.graph, .terminal])
    _ = s.notices.record(project: "p", pane: pane, kind: .exited, exitCode: 0)
    try r.execute("pane.close", state: &s).get()
    #expect(s.terminal(key) == nil && s.launches[pane] == nil)
  }

  /// A layout saved while Mates' agents were tabs opens with them in the background, even one that was the only pane.
  @Test func anOldLayoutsMateTabsGoToTheBackground() throws {
    var l = WorkspaceLayout()
    l.tree = PaneTree(single: .terminal)
    l.launches[1] = { var a = AgentLaunch(profile: "claude", cwd: "/tmp"); a.card = "/t/a.md"; return a }()
    let json = try JSONEncoder().encode(l)
    #expect(!String(decoding: json, as: UTF8.self).contains("backgroundIDs"), "as the older version wrote it")
    let now = try JSONDecoder().decode(WorkspaceLayout.self, from: json)
    #expect(now.tree.isValid && now.tree.isHidden(1) && now.tree.leaves.map(\.kind) == [.editor] && now.launches[1] != nil)
  }

  /// Asking a finished thread for more (agent.send to its live pane) makes its card 作業中 again, in the list and the thread.
  @Test func aFinishedCardWorksAgainWhenItsAgentReportsWorking() {
    var t = ClairTodo(path: "/x.md", title: "x"); t.result = "ok"
    var s = WorkbenchState()
    let session = AgentSession(project: "p", pane: 1, title: "c", cwd: "/", status: .running, activity: nil, sessionID: nil)
    #expect(s.cardState(t, session: session, sheet: false) == .done, "nothing reported: still done")
    s.agentReports[NotificationLog.paneKey("p", 1)] = AgentReport(state: .working)
    #expect(s.cardState(t, session: session, sheet: false) == .running)
    s.agentReports[NotificationLog.paneKey("p", 1)] = AgentReport(state: .done)
    #expect(s.cardState(t, session: session, sheet: false) == .done)
  }

  /// Clair keeps quiet about a finished Mate request only: a failure, a stop without a report, a turn still going and a
  /// card that is not in the Mate list are announced.
  @Test func onlyAFinishedMateRequestIsQuiet() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let path = try Self.card(home, "quiet", project: "p")
    try Self.read(path).with { $0.mate = true }.save()
    try s.runTodo(path: path, home: home)
    let key = try #require(try Self.read(path).agent), t = try #require(s.terminal(key))
    func finished(_ report: AgentReport.State = .done, _ change: (inout ClairTodo) -> Void) throws -> Bool {
      try Self.read(path).with(change).save()
      s.agentReports[NotificationLog.paneKey(t.project, t.pane)] = AgentReport(state: report)
      return s.mateFinished(in: t.project, pane: t.pane)
    }
    #expect(try !finished { $0.result = nil })
    #expect(try !finished { $0.result = "failed" })
    #expect(try finished { $0.result = "ok" })
    #expect(try !finished(.working) { _ in })
    #expect(try !finished(.blocked) { _ in }, "a permission prompt in a thread asked for more")
    #expect(try !finished { $0.mate = false })
    #expect(!s.mateFinished(in: t.project, pane: 99))
  }

  /// 2026-12-22: 「完了にする」 did nothing while the agent was still at it after its report, or a sheet was open.
  @Test func theOwnersDoneWinsOverWorkingAndASheet() {
    var t = ClairTodo(path: "/x.md", title: "x", done: true); t.result = "ok"
    var s = WorkbenchState()
    let session = AgentSession(project: "p", pane: 1, title: "c", cwd: "/", status: .running, activity: nil, sessionID: nil)
    s.agentReports[NotificationLog.paneKey("p", 1)] = AgentReport(state: .working)
    #expect(s.cardState(t, session: session, sheet: false) == .done)
    #expect(s.cardState(t, session: session, sheet: true) == .done)
  }

  /// A request called done while its agent works still holds the repository, and running it again takes the 完了 back.
  @Test func aCardCalledDoneWhileWorkingIsStillBusyAndRunsAgain() throws {
    let home = try Self.home()
    var s = try Self.state(home)
    let first = try Self.card(home, "first", project: "p"), second = try Self.card(home, "second", project: "p")
    try s.runTodo(path: first, home: home)
    let key = try #require(try Self.read(first).agent), t = try #require(s.terminal(key))
    s.agentReports[NotificationLog.paneKey(t.project, t.pane)] = AgentReport(state: .working)
    try Self.read(first).with { $0.done = true; $0.result = "ok"; $0.session = "0b8f6f2e-6a4b-4c57-9a3e-2f1d2c3b4a59" }.save()
    try s.runTodo(path: second, home: home)
    let other = try #require(try Self.read(second).agent)
    #expect(Self.launch(s, other)?.opening?.contains("git worktree add") == true)
    s.closeTerminal(key)
    try s.runTodo(path: first, message: "もう少し", home: home)
    let again = try Self.read(first)
    #expect(!again.done && again.result == "ok")
  }

  /// Claude Code's own status corrects a report no hook will: a turn that ended without Stop, a permission given in the terminal.
  @Test func aReportIsSettledByClaudeCodesStatus() {
    #expect(AgentReport(state: .working).settled(by: "idle") == AgentReport(state: .done, seen: true))
    #expect(AgentReport(state: .blocked).settled(by: "busy") == AgentReport(state: .working))
    for (state, status) in [(AgentReport.State.working, "busy"), (.blocked, "waiting"), (.done, "idle"), (.done, "busy"), (.working, nil)] as [(AgentReport.State, String?)] {
      #expect(AgentReport(state: state).settled(by: status) == nil)
    }
  }

  @Test func oldWorkflowKeysLoadAndStayInTheFile() throws {
    let text = "---\ntitle: \"old\"\npriority: 2\ndone: false\nstage: \"impl\"\nlane: \"code\"\nretry: \"1\"\ndifficulty: \"complex\"\nresult: \"ok\"\n---\nbody\n"
    let t = ClairTodo.parse(path: "/x.md", text: text)
    #expect(t.result == "ok" && t.extra["stage"] == "impl" && t.extra["difficulty"] == "complex")
    #expect(WorkbenchState().cardState(t, session: nil, sheet: false) == .done)
    let out = t.render(onto: text)
    #expect(out.contains("stage: \"impl\"") && out.contains("lane: \"code\"") && out.hasSuffix("body\n"))
  }

  @Test(arguments: [
    (ClairTodo(path: "/a.md", title: "a"), false, TodoBoardCard.State.idle, "inbox"),
    (ClairTodo(path: "/b.md", title: "b").with { $0.result = "ok" }, false, .done, "done"),
    (ClairTodo(path: "/c.md", title: "c", done: true), false, .done, "done"),
    (ClairTodo(path: "/d.md", title: "d").with { $0.result = "failed" }, false, .failed, "failed"),
    (ClairTodo(path: "/e.md", title: "e").with { $0.agent = "/gone#3" }, false, .unreported, "failed"),
    (ClairTodo(path: "/f.md", title: "f").with { $0.agent = "/gone#3" }, true, .blocked, "blocked"),
    (ClairTodo(path: "/g.md", title: "g").with { $0.result = "failed" }, true, .blocked, "blocked"),
    (ClairTodo(path: "/h.md", title: "h").with { $0.result = "ok" }, true, .blocked, "blocked"),
  ])
  func columnsAreStates(todo: ClairTodo, sheet: Bool, want: TodoBoardCard.State, column: String) {
    let state = WorkbenchState().cardState(todo, session: nil, sheet: sheet)
    #expect(state == want)
    #expect(TodoBoardCard(todo: todo, project: nil, pane: nil, state: state).column == column)
  }

  @Test func onlyTheGUIRunsACard() {
    let ids = Set(CommandRegistry.workbench.commands.map(\.id))
    #expect(CommandRegistry.workbench.commands.first { $0.id == "todo.run" }?.aiAvailable == false)
    #expect(ids.isDisjoint(with: ["todo.move", "todo.skill", "concierge.open", "concierge.close", "concierge.archive", "settings.concierge"]))
  }

  @Test func boardArchivesOldDoneCardsAndSearches() throws {
    let home = try Self.home()
    let now = Date()
    func done(_ title: String, daysAgo: Double) throws -> ClairTodo {
      let path = try Self.card(home, title)
      return try Self.read(path).with {
        $0.result = "ok"; $0.doneAt = ISO8601DateFormatter().string(from: now.addingTimeInterval(-daysAgo * 86400))
      }
    }
    let recent = try done("recent", daysAgo: 1), old = try done("old", daysAgo: 8)
    let inbox = [ClairTodo(path: "/a.md", title: "low", priority: 3), ClairTodo(path: "/b.md", title: "high late", priority: 1, due: "2026-12-01"),
                 ClairTodo(path: "/c.md", title: "high soon", priority: 1, due: "2026-11-20")]
    // Put aside for later, or taken back from there: it stays out of 過去 however old.
    for later in ["2026-12-01T00:00:00.000Z", "false"] {
      #expect(WorkbenchState().board([old.with { $0.later = later }], now: now).archived.isEmpty)
    }
    let (cards, archived) = WorkbenchState().board(inbox + [recent, old], now: now)
    #expect(archived.map(\.todo.title) == ["old"])
    #expect(cards.map(\.todo.title) == ["high soon", "high late", "low", "recent"])
    #expect(TodoBoardCard.search(cards, "HIGH soon").map(\.todo.title) == ["high soon"])
    #expect(TodoBoardCard.search(cards, "body recent").map(\.todo.title) == ["recent"])
    #expect(TodoBoardCard.search(cards, "").count == cards.count)
  }

  /// Brought back from 過去 it stays in the list, however long done; put aside, it leaves the archive.
  @Test func aCardBroughtBackStaysOutOfThePast() {
    var t = ClairTodo(path: "/a.md", title: "old")
    t.result = "ok"; t.doneAt = "2020-01-01T00:00:00Z"
    #expect(WorkbenchState().board([t]).archived.count == 1)
    t.put(archived: false, later: nil)
    #expect(WorkbenchState().board([t]).archived.isEmpty && t.laterAt == nil)
    t.put(archived: true, later: nil)
    #expect(t.archived && t.later == nil)
    t.put(archived: nil, later: true)
    #expect(!t.archived && t.laterAt != nil)
    t.put(archived: nil, later: false)
    #expect(t.later == "false")
  }

  @Test func searchReReadsAnArtifactOnceItChanges() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "clair-search-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let note = dir.appending(path: "research.md")
    try "first Finding".write(to: note, atomically: true, encoding: .utf8)
    let card = [TodoBoardCard(todo: ClairTodo(path: "/x.md", title: "x"), project: nil, pane: nil, state: .idle, artifacts: [note.path])]
    #expect(TodoBoardCard.search(card, "finding").count == 1)
    try "second".write(to: note, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: note.path)
    #expect(TodoBoardCard.search(card, "finding").isEmpty)
    #expect(TodoBoardCard.search(card, "second").count == 1)
  }

  @Test func cardSkillMatchesTheRepoFile() throws {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../.agents/skills/\(ClairCardSkill.name)/SKILL.md")
    #expect(ClairCardSkill.markdown == (try String(contentsOf: repo, encoding: .utf8)))
  }

  @Test func sweepSkillMatchesTheRepoFile() throws {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../.agents/skills/\(ClairSweepSkill.name)/SKILL.md")
    #expect(ClairSweepSkill.markdown == (try String(contentsOf: repo, encoding: .utf8)))
  }
}
