import XCTest

@testable import ClairWorkspace

/// V07: agent launch profiles run as raw terminals in the Project root.
final class WorkbenchAgentLaunchTests: XCTestCase {
  let r = CommandRegistry.workbench

  func opened() throws -> (WorkbenchState, String) {
    let dir = URL.temporaryDirectory.appending(path: "clair-v07-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var s = WorkbenchState()
    try r.execute("project.open", ["path": .string(dir.path)], state: &s).get()
    s.tree = PaneTree()  // editor | agent / terminal: the layout these tests place into, not the single-editor default
    return (s, dir.path)
  }

  // #71: a post from a terminal is recorded on that pane, so the pane's mute applies.
  func testNoticePostFromTerminalHonoursPaneMute() throws {
    var (s, root) = try opened()
    let req = WorkbenchIPCRequest(command: "notice.post", input: ["title": .string("x")], caller: WorkbenchState.terminalKey(root, 2)).callerAsParent()
    s.notices.mutedPanes.insert(NotificationLog.paneKey(s.project, 2))
    XCTAssertNoThrow(try r.execute(req.command, req.input, state: &s).get())
    XCTAssertEqual(s.notices.items.first?.pane, 2)
    XCTAssertEqual(s.notices.unread(s.project), 0)
  }

  // An HTML preview asked for from a terminal in a Project that is not shown opens in that terminal's Project.
  func testPreviewFromTerminalOpensInCallersProject() throws {
    var (s, root) = try opened()
    let caller = s.project
    let other = URL.temporaryDirectory.appending(path: "clair-preview-other-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
    try r.execute("project.open", ["path": .string(other.path)], state: &s).get()
    XCTAssertNotEqual(s.project, caller)
    let html = URL.temporaryDirectory.appending(path: "clair-artifact-\(UUID().uuidString).html")
    try "<h1>x</h1>".write(to: html, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: html) }
    let req = WorkbenchIPCRequest(command: "file.preview", input: ["path": .string(html.path)], caller: WorkbenchState.terminalKey(root, 2)).callerAsParent()
    for id in ["tool.add", "tool.open"] {
      XCTAssertEqual(WorkbenchIPCRequest(command: id, caller: "/r#2").callerAsParent().input["parent"], .string("/r#2"))
    }
    _ = try r.execute(req.command, req.input, state: &s).get()
    XCTAssertEqual(s.project, caller)
    XCTAssertEqual(s.tree.leaves.filter { $0.kind == .preview }.count, 1)
    XCTAssertTrue(s.layouts[s.projects.first { $0.path == other.path }!.name]?.tree.leaves.allSatisfy { $0.kind != .preview } ?? true)
  }

  // #72: a schedule launches into its Project without switching the shown one; a missing Project fails.
  func testLaunchIntoAnotherProjectKeepsTheShownOne() throws {
    var (s, _) = try opened()
    let other = URL.temporaryDirectory.appending(path: "clair-72-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
    try r.execute("project.open", ["path": .string(other.path)], state: &s).get()
    let otherName = s.project
    try r.execute("project.switch", ["name": .string(s.projects[0].name)], state: &s).get()
    let shown = s.project
    _ = try r.execute("agent.launch", ["profile": .string("claude"), "prompt": .string("hi"), "project": .string(otherName)], confirmed: true, state: &s).get()
    XCTAssertEqual(s.project, shown)
    XCTAssertTrue(s.agentSessions.contains { $0.project == otherName })
    // agent.send reaches that child by key though its Project is not shown (a headless Plan child, say).
    let child = WorkbenchState.terminalKey(other.path, try XCTUnwrap(s.agentSessions.first { $0.project == otherName }).pane)
    var sent: [String] = []
    WorkbenchState.keyInput = { k, t in sent.append("\(k) \(t)"); return true }
    defer { WorkbenchState.keyInput = { _, _ in false } }
    XCTAssertEqual(try r.execute("agent.send", ["key": .string(child), "text": .string("hi")], confirmed: true, state: &s).get(), .ok)
    XCTAssertEqual(sent, ["\(child) hi"])
    XCTAssertEqual(r.execute("agent.launch", ["profile": .string("claude"), "project": .string("gone")], confirmed: true, state: &s).failure?.code, .preconditionFailed)
  }

  func testLaunchNeedsConfirmationAndIsAIAvailableForV16() throws {
    var (s, _) = try opened()
    XCTAssertEqual(r.commands.first { $0.id == "agent.launch" }?.aiAvailable, true)
    XCTAssertEqual(r.execute("agent.launch", ["profile": .string("claude")], state: &s).failure?.code, .confirmationRequired)
    XCTAssertTrue(s.launches.isEmpty)
    XCTAssertEqual(r.execute("agent.launch", ["profile": .string("rm")], confirmed: true, state: &s).failure?.code, .invalidInput)
  }

  func testMultipleLaunchesGetOwnPanesInProjectRootAndCloseDropsThem() throws {
    var (s, root) = try opened()
    s.panesClosed = true
    let a = try r.execute("agent.launch", ["profile": .string("claude")], confirmed: true, state: &s).get()
    XCTAssertFalse(s.panesClosed)
    let b = try r.execute("agent.launch", ["profile": .string("codex")], confirmed: true, state: &s).get()
    guard case .pane(let ida) = a, case .pane(let idb) = b else { return XCTFail() }
    XCTAssertNotEqual(ida, idb)
    XCTAssertEqual(s.launches[ida], AgentLaunch(profile: "claude", cwd: root))
    XCTAssertEqual(s.launches[idb]?.command, "codex")
    XCTAssertTrue(s.tree.leaves.contains { $0.id == idb && $0.kind == .terminal })
    try r.execute("pane.close", state: &s).get()
    XCTAssertNil(s.launches[idb])
    XCTAssertNotNil(s.launches[ida])
  }

  // A launch with no pane to split beside (the concierge's children, TODO column agents) opens side by side.
  func testLaunchWithoutParentPaneSplitsSideBySide() throws {
    func axis(_ n: PaneTree.Node, _ id: Int) -> PaneTree.Axis? {
      guard case .split(let ax, _, let a, let b) = n else { return nil }
      if case .leaf(id, _) = b { return ax }
      return axis(a, id) ?? axis(b, id)
    }
    var (s, _) = try opened()
    try r.execute("pane.focus", ["id": .int(3)], state: &s).get()
    guard case .pane(let right) = try r.execute("agent.launch", ["profile": .string("claude")], confirmed: true, state: &s).get() else { return XCTFail() }
    XCTAssertEqual(axis(s.tree.root, right), .horizontal)
    guard case .pane(let down) = try r.execute("agent.launch", ["profile": .string("claude"), "direction": .string("down")], confirmed: true, state: &s).get()
    else { return XCTFail() }
    XCTAssertEqual(axis(s.tree.root, down), .vertical)
  }

  func testResumeUsesProviderCommandAndRejectsUnsafeIDs() throws {
    XCTAssertEqual(AgentLaunch(profile: "claude", cwd: "/x", resume: "abc-123").command, "claude --resume abc-123")
    XCTAssertEqual(AgentLaunch(profile: "codex", cwd: "/x", resume: "abc-123").command, "codex resume abc-123")
    XCTAssertEqual(AgentLaunch(profile: "opencode", cwd: "/x", resume: "ses_1").command, "opencode --session ses_1")
    var (s, _) = try opened()
    XCTAssertEqual(r.execute("agent.launch", ["profile": .string("claude"), "resume": .string("x; rm -rf ~")], confirmed: true, state: &s).failure?.code, .preconditionFailed)
    XCTAssertTrue(s.launches.isEmpty)
  }

  func testOpeningStartsTheInteractiveAgentWithItsFirstMessage() throws {
    // Stays open (no batch `-p`, no AgentRun), and the message is one quoted argument.
    XCTAssertEqual(AgentLaunch(profile: "claude", cwd: "/x", opening: "read `a.json`; it's done").command, #"claude 'read `a.json`; it'\''s done'"#)
    XCTAssertEqual(AgentLaunch(profile: "opencode", cwd: "/x", opening: "go").command, "opencode --prompt 'go'")
    XCTAssertNil(AgentLaunch(profile: "claude", cwd: "/x", opening: "go").run)
    // Added folders follow the prompt, since `--add-dir` is variadic.
    XCTAssertEqual(AgentLaunch(profile: "claude", cwd: "/x", opening: "go", folders: ["/a b", "/c"]).command, "claude 'go' --add-dir '/a b' --add-dir '/c'")
    XCTAssertEqual(AgentLaunch(profile: "claude", cwd: "/x", resume: "s1", folders: ["/a"]).command, "claude --resume s1 --add-dir '/a'")
    XCTAssertEqual(AgentLaunch(profile: "codex", cwd: "/x", folders: ["/a"]).command, "codex")
    var (s, _) = try opened()
    let a = try r.execute("agent.launch", ["profile": .string("codex"), "opening": .string("go")], confirmed: true, state: &s).get()
    guard case .pane(let id) = a else { return XCTFail() }
    XCTAssertEqual(s.launches[id]?.command, "codex 'go'")
    // A CLI without an interactive first-message form, or both prompt and opening: refused before any pane.
    XCTAssertEqual(r.execute("agent.launch", ["profile": .string("aider"), "opening": .string("go")], confirmed: true, state: &s).failure?.code, .preconditionFailed)
    XCTAssertEqual(r.execute("agent.launch", ["profile": .string("claude"), "opening": .string("a"), "prompt": .string("b")], confirmed: true, state: &s).failure?.code, .preconditionFailed)
    XCTAssertEqual(s.launches.count, 1)
  }

  func testOnlyInteractiveLaunchesArePersisted() throws {
    var (s, _) = try opened()
    guard case .pane(let a) = try r.execute("agent.launch", ["profile": .string("claude"), "opening": .string("カード")], confirmed: true, state: &s).get()
    else { return XCTFail() }
    try r.execute("agent.launch", ["profile": .string("claude"), "prompt": .string("task")], confirmed: true, state: &s).get()
    let url = URL.temporaryDirectory.appending(path: "clair-v07-\(UUID().uuidString).json")
    try s.save(to: url)
    let restored = try XCTUnwrap(WorkbenchState.restore(from: url)).launches
    XCTAssertEqual(Array(restored.keys), [a])  // the delegated run would re-run its task
    XCTAssertEqual(restored[a]?.opening, "カード")
  }

  // Mobile registered-profile launch = this same command over V02 IPC: only a profile id, cwd is host-resolved.
  func testClientCannotChooseCwdOrCommand() throws {
    var (s, root) = try opened()
    _ = r.execute("agent.launch", ["profile": .string("claude"), "cwd": .string("/etc"), "command": .string("rm")], confirmed: true, state: &s)
    XCTAssertTrue(s.launches.values.allSatisfy { $0.cwd == root && $0.command == "claude" })
  }

  func testPaletteListsProfiles() throws {
    let (s, _) = try opened()
    XCTAssertEqual(r.paletteItems(.commands, query: "codex", state: s).map(\.input).filter { $0["profile"] != nil }, [["profile": .string("codex")]])
  }

  // agent registry: the settings "既定のAgent" picker and agent.launch's allowed profiles both
  // read the same AgentProfile registry, so a newly registered agent needs no change beyond `all`.
  func testDefaultAgentChoicesMatchRegisteredProfilesAndAreLaunchable() throws {
    XCTAssertEqual(WorkbenchState.choiceOptions["defaultAgent"], AgentProfile.all.map(\.id))
    var (s, _) = try opened()
    for id in ["gemini", "cursor-agent", "copilot", "aider"] {
      s.panesClosed = true
      let result = try r.execute("agent.launch", ["profile": .string(id)], confirmed: true, state: &s).get()
      guard case .pane(let pane) = result else { return XCTFail() }
      XCTAssertEqual(s.launches[pane]?.command, id)
    }
  }

  // Dragging a launched pane's header onto another pane moves the running session with it.
  func testSwapMovesLaunchToTheOtherPane() throws {
    var (s, _) = try opened()
    let a = try r.execute("agent.launch", ["profile": .string("claude")], confirmed: true, state: &s).get()
    guard case .pane(let ida) = a else { return XCTFail() }
    let untouched = s.tree.leaves.first { $0.id != ida && $0.kind == .terminal }!.id
    try r.execute("pane.swap", ["idA": .int(ida), "idB": .int(untouched)], state: &s).get()
    XCTAssertNil(s.launches[ida])
    XCTAssertEqual(s.launches[untouched]?.command, "claude")
  }

  func testSwapWithUnknownPaneFails() throws {
    var (s, _) = try opened()
    XCTAssertEqual(r.execute("pane.swap", ["idA": .int(1), "idB": .int(99)], state: &s).failure?.code, .preconditionFailed)
  }

  // V16: an agent in pane 2 fans out three children next to itself; focus and the other panes stay put.
  func testFanOutNextToParentWithoutStealingFocus() throws {
    var (s, root) = try opened()
    try r.execute("pane.focus", ["id": .int(3)], state: &s).get()
    let parent = WorkbenchState.terminalKey(root, 2)
    var keys: [String] = []
    for n in 1...3 {
      guard case .text(let key) = try r.execute(
        "agent.launch", ["profile": .string("claude"), "prompt": .string("task \(n) it's"), "parent": .string(parent)],
        confirmed: true, state: &s
      ).get() else { return XCTFail() }
      keys.append(key)
    }
    XCTAssertEqual(Set(keys).count, 3)
    XCTAssertEqual(s.tree.focused, 3)
    let l = try s.delegated(keys[0])
    XCTAssertEqual(l.parent, parent); XCTAssertEqual(l.cwd, root)
    XCTAssertTrue(l.command.hasPrefix("/bin/sh -c '"))
    XCTAssertTrue(l.command.contains("claude -p"))
    // unknown parent terminal: refused before anything opens
    XCTAssertEqual(r.execute("agent.launch", ["profile": .string("claude"), "parent": .string(root + "#99")], confirmed: true, state: &s).failure?.code, .preconditionFailed)
    // status only for delegated agents; output reads any terminal pane's screen through the GUI hook
    XCTAssertEqual(r.execute("agent.status", ["key": .string(parent)], state: &s).failure?.code, .preconditionFailed)
    XCTAssertEqual(r.execute("agent.output", ["key": .string(parent)], state: &s).failure?.code, .preconditionFailed)
    WorkbenchState.screenText = { _ in "a\nb\nc\n" }
    defer { WorkbenchState.screenText = { _ in nil } }
    XCTAssertEqual(try r.execute("agent.output", ["key": .string(parent), "lines": .int(2)], state: &s).get(), .text("b\nc"))
    // agent.send is a write, so an agent's call waits for approval (MCPGate); it types into the pane
    XCTAssertEqual(try r.preflight("agent.send", ["key": .string(parent), "text": .string("hi")], s).get(), .write)
    XCTAssertEqual(r.execute("agent.send", ["key": .string(root + "#99"), "text": .string("hi")], state: &s).failure?.code, .preconditionFailed)
    var sent: [String] = []
    WorkbenchState.screenInput = { _, t in sent.append(t); return true }
    defer { WorkbenchState.screenInput = { _, _ in false } }
    XCTAssertEqual(try r.execute("agent.send", ["key": .string(parent), "text": .string("hi")], state: &s).get(), .ok)
    XCTAssertEqual(sent, ["hi"])
  }

  // The recorded run: the generated command really records output and the exit status through `script`.
  func testDelegatedRunRecordsOutputAndExit() throws {
    var (s, root) = try opened()
    let bin = URL(fileURLWithPath: root).appending(path: "bin")
    try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
    try "#!/bin/sh\necho \"did: $2\"\nexit 3\n".write(to: bin.appending(path: "claude"), atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin.appending(path: "claude").path)
    guard case .text(let key) = try r.execute(
      "agent.launch", ["profile": .string("claude"), "prompt": .string("say 'hi'"), "parent": .string(WorkbenchState.terminalKey(root, 2))],
      confirmed: true, state: &s
    ).get() else { return XCTFail() }
    let l = try s.delegated(key)
    defer { for ext in ["log", "exit"] { try? FileManager.default.removeItem(at: AgentRun.directory.appending(path: "\(l.run!).\(ext)")) } }
    XCTAssertEqual(try r.execute("agent.status", ["key": .string(key)], state: &s).get(), .text("running"))
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/zsh")
    p.arguments = ["-c", l.command]
    p.environment = ["PATH": bin.path + ":/usr/bin:/bin"]
    p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    try p.run(); p.waitUntilExit()
    XCTAssertEqual(try r.execute("agent.status", ["key": .string(key)], state: &s).get(), .text("exited 3"))
    XCTAssertEqual(try r.execute("agent.output", ["key": .string(key)], state: &s).get(), .text("did: say 'hi'"))
  }

  // #75: a sandboxed child runs claude through sbx with the prompt as one argument; a missing sbx says so.
  func testSandboxedRunPassesPromptThroughSbx() throws {
    var (s, root) = try opened()
    let parent = WorkbenchState.terminalKey(root, 2)
    XCTAssertThrowsError(try r.preflight("agent.launch", ["profile": .string("codex"), "prompt": .string("x"), "sandbox": .bool(true)], s).get())
    let bin = URL(fileURLWithPath: root).appending(path: "bin")
    try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
    let cases: [(name: String, sbx: String?, exit: String, output: String)] = [
      ("runs in the sandbox", "#!/bin/sh\n[ \"$1\" = exec ] && for a; do last=$a; done && echo \"in $5: $last\"\nexit 0\n", "exited 0", "in clair-"),
      ("no sbx", nil, "exited 127", "sbx is not installed"),
    ]
    for c in cases {
      try? FileManager.default.removeItem(at: bin.appending(path: "sbx"))
      if let script = c.sbx {
        try script.write(to: bin.appending(path: "sbx"), atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin.appending(path: "sbx").path)
      }
      guard case .text(let key) = try r.execute(
        "agent.launch", ["profile": .string("claude"), "prompt": .string("say 'hi'; rm -rf $HOME"), "parent": .string(parent), "sandbox": .bool(true)],
        confirmed: true, state: &s
      ).get() else { return XCTFail(c.name) }
      let l = try s.delegated(key)
      defer { for ext in ["log", "exit"] { try? FileManager.default.removeItem(at: AgentRun.directory.appending(path: "\(l.run!).\(ext)")) } }
      XCTAssertEqual(l.sandbox, "clair-" + l.run!, c.name)
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/bin/zsh")
      p.arguments = ["-c", l.command]
      p.environment = ["PATH": bin.path + ":/usr/bin:/bin"]
      p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
      try p.run(); p.waitUntilExit()
      XCTAssertEqual(try r.execute("agent.status", ["key": .string(key)], state: &s).get(), .text(c.exit), c.name)
      guard case .text(let out) = try r.execute("agent.output", ["key": .string(key)], state: &s).get() else { return XCTFail(c.name) }
      XCTAssertTrue(out.hasPrefix(c.output), "\(c.name): \(out)")
      if c.sbx != nil { XCTAssertTrue(out.hasSuffix(": say 'hi'; rm -rf $HOME"), out) }
    }
  }

  // `agent.list`: every agent terminal with the key agent.status/output/close take; a run's exit file decides its status.
  func testListShowsKeysAndRecordedExit() throws {
    var (s, root) = try opened()
    let parent = WorkbenchState.terminalKey(root, 2)
    guard case .pane(let plain) = try r.execute("agent.launch", ["profile": .string("codex")], confirmed: true, state: &s).get(),
      case .text(let key) = try r.execute(
        "agent.launch", ["profile": .string("claude"), "prompt": .string("x"), "parent": .string(parent)], confirmed: true, state: &s
      ).get()
    else { return XCTFail() }
    XCTAssertEqual(r.commands.first { $0.id == "agent.list" }?.aiAvailable, true)
    XCTAssertEqual(try r.preflight("agent.list", [:], s).get(), .read)
    guard case .agents(let rows) = try r.execute("agent.list", state: &s).get() else { return XCTFail() }
    XCTAssertEqual(rows.map(\.key).sorted(), [WorkbenchState.terminalKey(root, plain), key].sorted())
    let child = try XCTUnwrap(rows.first { $0.key == key })
    XCTAssertEqual(child.profile, "claude"); XCTAssertEqual(child.parent, parent); XCTAssertEqual(child.status, "running")
    XCTAssertTrue(child.delegated)
    XCTAssertEqual(rows.first { $0.key != key }?.delegated, false)
    let run = try XCTUnwrap(s.delegated(key).run)
    let exit = AgentRun.directory.appending(path: "\(run).exit")
    try FileManager.default.createDirectory(at: AgentRun.directory, withIntermediateDirectories: true)
    try "3\n".write(to: exit, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: exit) }
    guard case .agents(let after) = try r.execute("agent.list", state: &s).get() else { return XCTFail() }
    XCTAssertEqual(after.first { $0.key == key }.map { [$0.status, "\($0.exitCode ?? -1)"] }, ["exited", "3"])
  }

  // Closing your own finished child is free; a running one or someone else's needs approval.
  func testCloseRiskAndPlacement() throws {
    var (s, root) = try opened()
    let parent = WorkbenchState.terminalKey(root, 2)
    guard case .text(let key) = try r.execute(
      "agent.launch", ["profile": .string("codex"), "prompt": .string("x"), "parent": .string(parent)], confirmed: true, state: &s
    ).get() else { return XCTFail() }
    XCTAssertEqual(try r.preflight("agent.close", ["key": .string(key), "parent": .string(parent)], s).get(), .write)  // still running
    let l = try s.delegated(key)
    try FileManager.default.createDirectory(at: AgentRun.directory, withIntermediateDirectories: true)
    let exit = AgentRun.directory.appending(path: "\(l.run!).exit")
    try "0\n".write(to: exit, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: exit) }
    XCTAssertEqual(try r.preflight("agent.close", ["key": .string(key), "parent": .string(parent)], s).get(), .read)
    XCTAssertEqual(try r.preflight("agent.close", ["key": .string(key), "parent": .string(root + "#3")], s).get(), .write)
    let focused = s.tree.focused
    try r.execute("agent.close", ["key": .string(key), "parent": .string(parent)], state: &s).get()
    XCTAssertEqual(s.tree.focused, focused)
    XCTAssertNil(s.terminal(key))
  }

  // The review chat is interactive (no run id, so not agent.close's) and must close even after a Project switch.
  func testCloseTerminalInAnotherProject() throws {
    var (s, root) = try opened()
    guard case .pane(let pane) = try r.execute("agent.launch", ["profile": .string("claude")], confirmed: true, state: &s).get()
    else { return XCTFail() }
    let key = WorkbenchState.terminalKey(root, pane)
    let other = URL.temporaryDirectory.appending(path: "clair-v07-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
    try r.execute("project.open", ["path": .string(other.path)], state: &s).get()
    XCTAssertNotNil(s.terminal(key))
    s.closeTerminal(key)
    XCTAssertNil(s.terminal(key))
    XCTAssertNil(s.withLayoutCopy(URL(fileURLWithPath: root).lastPathComponent).launches[pane])
  }
}

/// An agent's own hooks report working / blocked / done through `agent.report`.
final class AgentReportTests: XCTestCase {
  let r = CommandRegistry.workbench

  func testReportDrivesStatusAndFocusTurnsDoneIdle() throws {
    let (base, root) = try WorkbenchAgentLaunchTests().opened()
    var s = base
    guard case .pane(let pane) = try r.execute("agent.launch", ["profile": .string("claude")], confirmed: true, state: &s).get() else { return XCTFail() }
    let key = WorkbenchState.terminalKey(root, pane)
    XCTAssertEqual(r.commands.first { $0.id == "agent.report" }?.aiAvailable, true)
    // The IPC layer fills `parent` from the caller's terminal; without one there is nothing to report on.
    XCTAssertEqual(r.execute("agent.report", ["state": .string("done")], state: &s).failure?.code, .preconditionFailed)
    XCTAssertEqual(r.execute("agent.report", ["state": .string("sleeping"), "parent": .string(key)], state: &s).failure?.code, .invalidInput)
    func status() -> String? { s.agentList.first { $0.pane == pane }?.status }
    XCTAssertEqual(status(), "running")
    try r.execute("agent.report", ["state": .string("blocked"), "parent": .string(key)], state: &s).get()
    XCTAssertEqual(status(), "blocked")
    // A bell from the same turn does not override the agent's own report.
    s.notices.record(project: s.project, pane: pane, kind: .bell)
    try r.execute("agent.report", ["state": .string("done"), "parent": .string(key)], state: &s).get()
    XCTAssertEqual(status(), "done")
    try r.execute("pane.focus", ["id": .int(pane)], state: &s).get()
    XCTAssertEqual(status(), "idle")
    try r.execute("agent.report", ["state": .string("working"), "parent": .string(key)], state: &s).get()
    XCTAssertEqual(status(), "running")
    // Exit outranks any report.
    s.notices.record(project: s.project, pane: pane, kind: .exited, exitCode: 0)
    XCTAssertEqual(status(), "exited")
  }

  func testReportedSessionResumesOnlyWhereTheShellIsGone() throws {
    let (base, root) = try WorkbenchAgentLaunchTests().opened()
    var s = base
    guard case .pane(let a) = try r.execute("agent.launch", ["profile": .string("claude")], confirmed: true, state: &s).get(),
      case .pane(let b) = try r.execute("agent.launch", ["profile": .string("claude")], confirmed: true, state: &s).get()
    else { return XCTFail() }
    let id = "8f0c2c1e-aa11-4b3c-9d2e-123456789abc"
    try r.execute("agent.report", ["state": .string("done"), "session": .string(id), "parent": .string(WorkbenchState.terminalKey(root, a))], state: &s).get()
    try r.execute("agent.report", ["state": .string("done"), "session": .string(id), "parent": .string(WorkbenchState.terminalKey(root, b))], state: &s).get()
    // A hook that could not read the id sends it empty: the report still counts, the session is kept.
    try r.execute("agent.report", ["state": .string("working"), "session": .string(""), "parent": .string(WorkbenchState.terminalKey(root, b))], state: &s).get()
    XCTAssertEqual(s.launches[a]?.session, id)
    XCTAssertEqual(s.launches[a]?.command, "claude")  // never changes under a live shell
    s.resumeReportedAgents(live: { $0 == WorkbenchState.terminalKey(root, b) })
    XCTAssertEqual(s.launches[a]?.command, "claude --resume \(id)")
    XCTAssertEqual(s.launches[b]?.command, "claude")
  }

  func testCallerBecomesTheReportingTerminal() {
    let req = WorkbenchIPCRequest(command: "agent.report", input: ["state": .string("done"), "parent": .string("/x#9")], caller: "/p#2")
    XCTAssertEqual(req.callerAsParent().input["parent"], .string("/p#2"))
  }
}

final class ClairClaudeHooksTests: XCTestCase {
  func testInstallAddsOurHooksBesideTheUsersAndUninstallRemovesOnlyOurs() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let url = ClairClaudeEditor.settings(home: home)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(#"{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}"#.utf8).write(to: url)
    XCTAssertFalse(ClairClaudeHooks.isInstalled(home: home))
    try ClairClaudeHooks.install(home: home)
    try ClairClaudeHooks.install(home: home)  // reinstall replaces, never duplicates
    XCTAssertTrue(ClairClaudeHooks.isInstalled(home: home))
    var json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    var hooks = json["hooks"] as! [String: [[String: Any]]]
    XCTAssertEqual(hooks["Stop"]?.count, 2)
    XCTAssertEqual(hooks["Notification"]?.first?["matcher"] as? String, "permission_prompt|elicitation_dialog")
    XCTAssertTrue(((hooks["Stop"]?.last?["hooks"] as? [[String: Any]])?.first?["command"] as? String)?.contains("$CLAIR_TERMINAL_KEY") == true)
    try ClairClaudeHooks.uninstall(home: home)
    json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    hooks = json["hooks"] as! [String: [[String: Any]]]
    XCTAssertEqual(Array(hooks.keys), ["Stop"])
    XCTAssertEqual((hooks["Stop"]?.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String, "say done")
    XCTAssertEqual(json["model"] as? String, "opus")
  }

  func testDoneHookPassesTheLastReplyAndOldInstallsNeedReinstall() throws {
    let done = ClairClaudeHooks.command("done")
    XCTAssertTrue(done.contains("last_assistant_message") && done.contains("message="))
    XCTAssertFalse(ClairClaudeHooks.command("working").contains("message="))
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let url = ClairClaudeEditor.settings(home: home)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let old = ["UserPromptSubmit", "PostToolUse", "Notification", "Stop"].map { #""\#($0)":[{"hooks":[{"type":"command","command":"clair agent.report state=x"}]}]"# }
    try Data(#"{"hooks":{\#(old.joined(separator: ","))}}"#.utf8).write(to: url)
    XCTAssertFalse(ClairClaudeHooks.isInstalled(home: home))
    try ClairClaudeHooks.install(home: home)
    XCTAssertTrue(ClairClaudeHooks.isInstalled(home: home))
  }
}

/// ADR-0042: the harness every agent in a Clair terminal starts with.
final class ClairHarnessTests: XCTestCase {
  func testHooksHandTheHarnessAndRedirectTerminalQuestions() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try ClairClaudeHooks.install(home: home)
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: ClairClaudeEditor.settings(home: home))) as! [String: Any]
    let hooks = json["hooks"] as! [String: [[String: Any]]]
    let start = (hooks["SessionStart"]?.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String
    XCTAssertTrue(start?.contains("$CLAIR_TERMINAL_KEY") == true && start?.contains("clair harness") == true)
    XCTAssertEqual(hooks["PreToolUse"]?.first?["matcher"] as? String, "AskUserQuestion")
    // The deny reason is printed JSON Claude Code reads; it must stay valid.
    let ask = ClairClaudeHooks.askRedirect
    let printed = try XCTUnwrap(ask.range(of: "'{").map { String(ask[ask.index(after: $0.lowerBound)...]) }?.components(separatedBy: "}}'").first) + "}}"
    let out = try JSONSerialization.jsonObject(with: Data(printed.utf8)) as! [String: [String: String]]
    XCTAssertEqual(out["hookSpecificOutput"]?["permissionDecision"], "deny")
    try ClairClaudeHooks.uninstall(home: home)
    XCTAssertNil((try JSONSerialization.jsonObject(with: Data(contentsOf: ClairClaudeEditor.settings(home: home))) as! [String: Any])["hooks"])
  }

  func testContextAppendsTheOwnersRules() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    XCTAssertEqual(ClairHarness.context(home: home), ClairHarness.markdown)
    let rules = home.appending(path: ".clair/rules")
    try FileManager.default.createDirectory(at: rules, withIntermediateDirectories: true)
    try Data("b のルール".utf8).write(to: rules.appending(path: "b.md"))
    try Data("a のルール\n".utf8).write(to: rules.appending(path: "a.md"))
    try Data("無視".utf8).write(to: rules.appending(path: "c.txt"))
    XCTAssertTrue(ClairHarness.context(home: home).hasSuffix("(~/.clair/rules)\n\na のルール\n\nb のルール"))
  }

  func testAttachNeedsAClairTerminalAndMakesItTheCardsAgent() throws {
    let dir = URL.temporaryDirectory.appending(path: "clair-attach-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var s = WorkbenchState()
    try CommandRegistry.workbench.execute("project.open", ["path": .string(dir.path)], state: &s).get()
    s.tree = PaneTree()
    let key = WorkbenchState.terminalKey(dir.path, 2)
    XCTAssertEqual(CommandRegistry.workbench.preflight("todo.attach", ["title": .string("x")], s).failure?.code, .preconditionFailed)
    XCTAssertEqual(WorkbenchIPCRequest(command: "todo.attach", input: ["title": .string("x")], caller: key).callerAsParent().input["parent"], .string(key))
    XCTAssertFalse(s.cardAgent(key, path: "/c.md"))
    s.attachedCards[key] = "/c.md"
    XCTAssertTrue(s.cardAgent(key, path: "/c.md") && !s.cardAgent(key, path: "/d.md"))
    XCTAssertFalse(s.cardAgent(dir.path + "#99", path: "/c.md"), "a pane that is gone owns nothing")
  }
}

extension ClairHarnessTests {
  func testAttachedCardsSurviveARestartAndLeaveWithTheirPane() throws {
    let dir = URL.temporaryDirectory.appending(path: "clair-attach-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var s = WorkbenchState()
    try CommandRegistry.workbench.execute("project.open", ["path": .string(dir.path)], state: &s).get()
    s.tree = PaneTree()
    let key = WorkbenchState.terminalKey(dir.path, 2)
    s.attachedCards[key] = "/not/a/card.md"
    let url = dir.appending(path: "ws.json")
    try s.save(to: url)
    XCTAssertEqual(WorkbenchState.restore(from: url, scanFiles: false)?.attachedCards, [:], "only cards that still exist come back")
    s.closeTerminal(key)
    XCTAssertNil(s.attachedCards[key])
  }
}

extension ClairHarnessTests {
  func testAChatPaneAsksThroughACardLikeATerminal() throws {
    let dir = URL.temporaryDirectory.appending(path: "clair-chat-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var s = WorkbenchState()
    try CommandRegistry.workbench.execute("project.open", ["path": .string(dir.path)], state: &s).get()
    s.tree = PaneTree()
    s.chats[1] = "abc"  // pane 1 shows the chat
    let key = WorkbenchState.chatKey("abc")
    XCTAssertEqual(s.chat(key)?.pane, 1)
    XCTAssertNil(s.chat(WorkbenchState.chatKey("gone")))
    XCTAssertNil(CommandRegistry.workbench.preflight("todo.attach", ["title": .string("x"), "parent": .string(key)], s).failure)
    XCTAssertNotNil(CommandRegistry.workbench.preflight("todo.attach", ["title": .string("x"), "parent": .string("chat:gone")], s).failure)
    s.attachedCards[key] = "/c.md"
    XCTAssertTrue(s.cardAgent(key, path: "/c.md"))
    s.chats = [:]
    XCTAssertFalse(s.cardAgent(key, path: "/c.md"), "a closed chat owns nothing")
  }

  func testTheChatHarnessKeepsTheSheetButNotTheSubordinateContract() {
    let chat = ClairHarness.context(home: URL(fileURLWithPath: "/nonexistent"), chat: true)
    XCTAssertTrue(chat.contains("clair ask post") && chat.contains("## 道具と記録") && chat.contains("## Clair を育てる"))
    XCTAssertFalse(chat.contains("結果: <") || chat.contains("## 仕事の進め方"))
  }
}
