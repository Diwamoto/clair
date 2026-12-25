import XCTest

@testable import ClairWorkspace

/// V04: Project open/switch, real file tree, persistence and safe degradation.
final class WorkbenchProjectTests: XCTestCase {
  let r = CommandRegistry.workbench
  var tmp: URL!

  override func setUpWithError() throws {
    tmp = URL.temporaryDirectory.appending(path: "clair-v04-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
  }

  override func tearDown() { try? FileManager.default.removeItem(at: tmp) }

  func folder(_ name: String, _ files: [String]) throws -> String {
    let root = tmp.appending(path: name)
    for f in files {
      let u = root.appending(path: f)
      try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data("x".utf8).write(to: u)
    }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root.path
  }

  func open(_ path: String, _ s: inout WorkbenchState) {
    XCTAssertNoThrow(try r.execute("project.open", ["path": .string(path)], state: &s).get())
  }

  /// Only the 除外するファイル names (default `.DS_Store`) are left out; build folders are listed like any other.
  func testOpenNonGitFolderShowsAllButExcludedAndSymlinks() throws {
    let a = try folder("a", ["src/main.swift", "README.md", "node_modules/x/y.js", ".build/z", ".DS_Store", "src/.DS_Store"])
    try FileManager.default.createSymbolicLink(atPath: a + "/link", withDestinationPath: "/etc")
    var s = WorkbenchState()
    open(a, &s)
    XCTAssertEqual(s.project, "a")
    XCTAssertEqual(s.files.map(\.path), [".build/z", "node_modules/x/y.js", "src/main.swift", "README.md"])
    XCTAssertEqual(s.tabs, [])
    s.choices["filesExclude"] = "node_modules, *.md"
    defer { s.choices["filesExclude"] = WorkbenchFiles.defaultExclude }
    XCTAssertEqual(WorkbenchFiles.scan(a).map(\.path), [".build/z", "src/main.swift", ".DS_Store", "src/.DS_Store"].sorted(by: WorkbenchFiles.treeOrder))
    XCTAssertTrue(WorkbenchState.isValidChoice("filesExclude", "a,\nb") && !WorkbenchState.isValidChoice("filesExclude", "a\u{0}"))
  }

  /// A clone inside a plain folder (`~/Projects`) is scanned through its own Git: its ignored `data/` shows as a
  /// capped folder under its prefix and lists whole once opened.
  func testPlainFolderScansNestedRepoThroughGit() throws {
    let a = try folder("plain", ["top.txt", "repo/.gitignore", "repo/src/m.swift", "repo/data/db.sqlite"])
    try Data("data/\n".utf8).write(to: URL(fileURLWithPath: a + "/repo/.gitignore"))
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/git"); p.arguments = ["-C", a + "/repo", "init", "-q"]
    try p.run(); p.waitUntilExit()
    XCTAssertEqual(WorkbenchFiles.scan(a).map(\.path), ["repo/src/m.swift", "repo/.gitignore", "top.txt"])
    XCTAssertEqual(WorkbenchFiles.cappedFolders(root: a, folders: []), ["repo/data"])
    WorkbenchFiles.setOpened(["repo", "repo/data"], root: a, folders: [])
    defer { WorkbenchFiles.setOpened([], root: a, folders: []) }
    XCTAssertEqual(WorkbenchFiles.scan(a).first { $0.path == "repo/data/db.sqlite" }?.status, "!")
    XCTAssertEqual(WorkbenchFiles.cappedFolders(root: a, folders: []), [])
  }

  func testOpenRejectsNonDirectoryAndSamePathReusesProject() throws {
    let a = try folder("a", ["f"])
    var s = WorkbenchState()
    XCTAssertEqual(r.execute("project.open", ["path": .string(a + "/f")], state: &s).failure?.code, .preconditionFailed)
    XCTAssertEqual(r.execute("project.open", ["path": .string("relative")], state: &s).failure?.code, .preconditionFailed)
    open(a, &s); open(a, &s)
    XCTAssertEqual(s.projects.count, 1)
    let b = try folder("x/a", ["g"])
    open(b, &s)
    XCTAssertEqual(s.projects.map(\.name), ["a", "a 2"])
  }

  // ADR-0046: what is chosen on the left is the file tree's, search's and Git's; the right does not move.
  /// A worktree that is not on the left keeps its tab and terminal over a launch, from the older file and from today's.
  func testAWorktreeInTheBackgroundSurvivesALaunch() throws {
    let a = try folder("wa", ["one.txt"]), wt = try folder("wwt", ["two.txt"])
    var lw = WorkspaceLayout()
    lw.tabs = ["two.txt"]; lw.active = "two.txt"
    let shell = lw.tree.split(1, .horizontal, kind: .terminal)
    let url = try older([("wa", a, WorkspaceLayout()), ("wwt", wt, lw)], shown: "wa")
    var json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    json["projects"] = [["name": "wa", "path": a], ["name": "wwt", "path": wt, "origin": a, "branch": "x"]]
    try JSONSerialization.data(withJSONObject: json).write(to: url)
    for launch in 1...3 {
      let s = try XCTUnwrap(WorkbenchState.restore(from: url))
      XCTAssertEqual(Set(s.projects.map(\.name)), ["wa", "wwt"], "launch \(launch)")
      XCTAssertEqual(s.project, "wa"); XCTAssertTrue(s.tabs.contains(wt + "/two.txt"))
      XCTAssertNotNil(s.terminal("\(wt)#\(shell)"))
      try s.save(to: url)
    }
  }

  /// A file's pane may have the number another folder's terminal goes by; closing it ends no shell.
  func testClosingAFileEndsNoShell() throws {
    let a = try folder("ca", ["one.txt"]), b = try folder("cb", ["two.txt"])
    var la = WorkspaceLayout(), lb = WorkspaceLayout()
    la.tabs = ["one.txt"]; la.active = "one.txt"
    let mate = lb.tree.split(1, .horizontal, kind: .terminal), file = la.tree.split(1, .horizontal, kind: .preview)
    la.previews[file] = "one.txt"
    XCTAssertEqual(mate, file, "the number was used in both")
    var s = try XCTUnwrap(WorkbenchState.restore(from: older([("ca", a, la), ("cb", b, lb)], shown: "ca")))
    r.execute("project.switch", ["name": .string("cb")], state: &s)
    s.tree.focus(file)
    XCTAssertEqual(s.terminalKey(pane: file), "\(b)#\(mate)", "the fallback is that terminal's key")
    XCTAssertNil(s.closingShell)
    let pane = try XCTUnwrap(s.terminal("\(b)#\(mate)")).pane
    s.tree.focus(pane)
    XCTAssertEqual(s.closingShell, "\(b)#\(mate)")
  }

  /// The copy of the older file is whole, even after a crash while it was written; so is one of a file nobody can read.
  func testTheCopyIsWhole() throws {
    let a = try folder("ha", ["one.txt"]), gone = tmp.appending(path: "gone").path
    var far = WorkspaceLayout(); far.tree.reserve(40)
    let url = try older([("ha", a, WorkspaceLayout()), ("gone", gone, far)], shown: "ha")
    let data = try Data(contentsOf: url), dir = url.deletingLastPathComponent()
    let s = try XCTUnwrap(WorkbenchState.restore(from: url)), copy = dir.appending(path: try XCTUnwrap(s.migrated).name)
    XCTAssertGreaterThanOrEqual(s.tree.nextID, 40, "a Project whose disk is away keeps its numbers")
    try data.prefix(20).write(to: copy)
    try s.save(to: url)
    XCTAssertEqual(try Data(contentsOf: copy), data)
    try Data("{ cut".utf8).write(to: url)
    XCTAssertNil(WorkbenchState.restore(from: url))
    let kept = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("workspace.unreadable-") }
    XCTAssertEqual(try kept.map { try Data(contentsOf: dir.appending(path: $0)) }, [Data("{ cut".utf8)])
  }

  /// An agent's `tab.open` stays in its own repository.
  func testTabOpenDoesNotLeaveTheCallersFolder() throws {
    let a = try folder("ta", ["one.txt"]), b = try folder("tb", ["two.txt"])
    var s = WorkbenchState()
    open(b, &s); open(a, &s)
    s.acting = "tb"
    XCTAssertEqual(r.execute("tab.open", ["path": .string("two.txt")], state: &s).success, .ok)
    for out in ["../ta/one.txt", "x/../../ta/one.txt", a + "/one.txt"] {
      XCTAssertEqual(r.execute("tab.open", ["path": .string(out)], state: &s).failure?.code, .preconditionFailed, out)
    }
  }

  /// ADR-0046: every folder of ~/Projects can be chosen; being offered puts none of them on the list.
  func testTheFoldersOfProjectsAreOffered() throws {
    let tmp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), dir = tmp.appending(path: "Projects")
    defer { try? FileManager.default.removeItem(at: tmp) }
    for d in ["Projects/b/.git", "Projects/a", "Projects/.hidden", "Projects/open", "Projects/linked", "out/a"] {
      try FileManager.default.createDirectory(at: tmp.appending(path: d), withIntermediateDirectories: true)
    }
    try "gitdir: elsewhere".write(to: dir.appending(path: "linked/.git"), atomically: true, encoding: .utf8)
    try "x".write(to: dir.appending(path: "file"), atomically: true, encoding: .utf8)
    var s = WorkbenchState()
    for d in ["Projects/open", "out/a"] {
      let path = try XCTUnwrap(WorkbenchProject.normalized(tmp.appending(path: d).path))
      s.openProject(WorkbenchProject(name: URL(fileURLWithPath: path).lastPathComponent, path: path), scanFiles: false)
    }
    let offered = WorkbenchProject.offered(in: dir.path, besides: s.projects)
    XCTAssertEqual(offered.map(\.name), ["a 2", "b"])  // the other `a` has the name; a worktree stands under its repository
    XCTAssertEqual(s.projects.map(\.name), ["open", "a"])
    s.openProject(offered[0], scanFiles: false)
    XCTAssertEqual(s.project, "a 2")
    s.openProject(s.projects[0], scanFiles: false)
    XCTAssertEqual(s.projects.map(\.name), ["a", "a 2", "open"])  // the last used at the end
    XCTAssertEqual(WorkbenchProject.offered(in: dir.path + "/none", besides: []), [])
  }

  func testSwitchLeavesThePanesAlone() throws {
    var s = WorkbenchState()
    let a = try folder("a", ["one.txt"]), b = try folder("b", ["two.txt"])
    open(a, &s)
    r.execute("tab.open", ["path": .string("one.txt")], state: &s)
    r.execute("pane.splitRight", state: &s)
    guard case .pane(let shell)? = r.execute("terminal.new", state: &s).success else { return XCTFail() }
    s.expanded = ["src"]
    let before = s
    open(b, &s)
    XCTAssertEqual(s.files.map(\.path), ["two.txt"]); XCTAssertEqual(s.expanded, [])
    XCTAssertEqual(s.tree, before.tree); XCTAssertEqual(s.tabs, [a + "/one.txt"]); XCTAssertEqual(s.active, before.active)
    XCTAssertEqual(s.titlebarTabs, before.titlebarTabs); XCTAssertEqual(s.selectedTitlebarTab, before.selectedTitlebarTab)
    XCTAssertEqual(s.terminalKey(pane: shell), a + "#\(shell)")  // the shell is still a's
    r.execute("tab.open", ["path": .string("two.txt")], state: &s)
    XCTAssertEqual(s.tabs, [a + "/one.txt", b + "/two.txt"])
    guard case .pane(let other)? = r.execute("terminal.new", state: &s).success else { return XCTFail() }
    XCTAssertEqual(s.terminalKey(pane: other), b + "#\(other)")
    r.execute("project.switch", ["name": .string("a")], state: &s)
    XCTAssertEqual(s.expanded, ["src"])
    XCTAssertEqual(r.execute("project.switch", ["name": .string("zzz")], state: &s).failure?.code, .preconditionFailed)
  }

  // A call from a terminal works in that terminal's folder and leaves the left as it is.
  func testACallersFolderStandsInForTheOneOnTheLeft() throws {
    var s = WorkbenchState()
    let a = try folder("a", ["one.txt"]), b = try folder("b", ["two.txt"])
    open(a, &s)
    guard case .pane(let shell)? = r.execute("terminal.new", state: &s).success else { return XCTFail() }
    open(b, &s)
    XCTAssertEqual(s.terminalList.count, 0)
    s.acting = "a"
    XCTAssertEqual(s.terminalList.map(\.key), [a + "#\(shell)"])
    XCTAssertEqual(r.execute("tab.open", ["path": .string("one.txt")], state: &s).success, .ok)
    guard case .pane(let next)? = r.execute("terminal.new", state: &s).success else { return XCTFail() }
    XCTAssertEqual(s.terminalKey(pane: next), a + "#\(next)")
    s.acting = nil
    XCTAssertEqual(s.project, "b"); XCTAssertEqual(s.active, a + "/one.txt"); XCTAssertEqual(s.files.map(\.path), ["two.txt"])
  }

  // `project.list`: the names every other project.* command takes, and which one is active.
  func testListGivesNamesPathsAndActive() throws {
    var s = WorkbenchState()
    let a = try folder("a", ["one.txt"]), b = try folder("b", ["two.txt"])
    open(a, &s); open(b, &s)
    _ = try r.execute("project.rename", ["name": .string("a"), "label": .string("API")], state: &s).get()
    XCTAssertTrue(r.commands.first { $0.id == "project.list" }!.aiAvailable)
    guard case .projects(let active, let list) = try r.execute("project.list", state: &s).get() else { return XCTFail() }
    XCTAssertEqual(active, "b")
    XCTAssertEqual(list.map(\.name), ["a", "b"]); XCTAssertEqual(list.map(\.path), [a, b]); XCTAssertEqual(list[0].label, "API")
  }

  func testPersistRoundTripAndDegradation() throws {
    let a = try folder("a", ["one.txt", "two.txt"]), b = try folder("b", ["x"])
    var s = WorkbenchState()
    open(a, &s); open(b, &s)
    r.execute("project.switch", ["name": .string("a")], state: &s)
    r.execute("tab.open", ["path": .string("one.txt")], state: &s)
    r.execute("tab.open", ["path": .string("two.txt")], state: &s)
    s.dirty = [a + "/two.txt"]
    let url = tmp.appending(path: "ws.json")
    try s.save(to: url)

    try FileManager.default.removeItem(atPath: a + "/one.txt")  // stale tab
    let got = try XCTUnwrap(WorkbenchState.restore(from: url))
    XCTAssertEqual(got.project, "a")
    XCTAssertEqual(got.tabs, [a + "/two.txt"]); XCTAssertEqual(got.active, a + "/two.txt")
    XCTAssertTrue(got.dirty.isEmpty, "unsaved markers are not restored")
    XCTAssertEqual(got.projects.count, 2)

    try FileManager.default.removeItem(atPath: a)  // current root gone → falls to the survivor
    let got2 = try XCTUnwrap(WorkbenchState.restore(from: url))
    XCTAssertEqual(got2.projects.map(\.name), ["b"]); XCTAssertEqual(got2.project, "b")

    try Data("{not json".utf8).write(to: url)
    XCTAssertNil(WorkbenchState.restore(from: url))
  }

  /// An agent of a Project whose folder is gone stayed at the top of the Mate list, and a click on it did nothing.
  func testADroppedProjectTakesItsAgentsAlong() throws {
    let a = try folder("a", []), b = try folder("b", [])
    var s = WorkbenchState()
    open(a, &s)
    s.tree = PaneTree(single: .terminal)
    s.launches[s.tree.focused] = AgentLaunch(profile: "claude", cwd: a)
    open(b, &s)
    let url = tmp.appending(path: "ws.json")
    try s.save(to: url)
    XCTAssertEqual(try XCTUnwrap(WorkbenchState.restore(from: url)).agentSessions.map(\.project), ["a"])
    try FileManager.default.removeItem(atPath: a)
    let got = try XCTUnwrap(WorkbenchState.restore(from: url))
    XCTAssertEqual(got.agentSessions, [])
    XCTAssertEqual(got.runningAgents, 0, "nor does it keep the Mac awake")
  }

  /// A past chat (or a file) opened behind a maximized pane or a pane stacked onto its editor looked like a dead click.
  func testAnOpenedTabIsInSight() throws {
    func front(_ n: PaneTree.Node) -> [Int] {
      switch n {
      case .leaf(let id, _): [id]
      case .split(_, _, let x, let y): front(x) + front(y)
      case .stack(let selected, _): [selected]
      }
    }
    let root = try folder("a", ["one.txt"]), chat = AgentHistory.tabPrefix + "x"
    for before in [nil, "one.txt", chat] {
      for stacked in [false, true] {
        for maximized in [false, true] {
          var s = WorkbenchState()
          open(root, &s)
          s.tree = PaneTree(single: .editor)
          let editor = s.tree.focused
          if let before { s.openTab(before) }
          let other = s.tree.split(editor, .horizontal, kind: .terminal)
          if stacked { s.tree.stackLeaf(other, onto: editor) }
          s.tree.focus(other)
          if maximized { s.tree.toggleMaximize() }
          try r.execute("history.open", ["id": .string("x")], state: &s).get()
          let label = "before \(before ?? "-"), stacked \(stacked), maximized \(maximized)"
          let pane = try XCTUnwrap(s.editorPane(showing: chat), label)
          XCTAssertTrue(front(s.tree.maximized.flatMap(s.tree.frame(of:)) ?? s.tree.root).contains(pane), label)
          if !stacked { XCTAssertEqual(s.tree.focused, other, "the keyboard stays: \(label)") }
        }
      }
    }
  }

  func testAutoApproveTogglesSurviveRestore() throws {
    var s = WorkbenchState()
    s.toggles[WorkbenchState.autoApproveKey("agent.launch")] = true
    s.toggles[WorkbenchState.autoApproveKey("todo.update")] = false
    let url = tmp.appending(path: "ws.json")
    try s.save(to: url)
    let got = try XCTUnwrap(WorkbenchState.restore(from: url, scanFiles: false))
    XCTAssertEqual(got.toggles[WorkbenchState.autoApproveKey("agent.launch")], true)
    XCTAssertEqual(got.toggles[WorkbenchState.autoApproveKey("todo.update")], false)
  }

  /// Before ADR-0046 a layout named its files relative to its Project; they open as the same files.
  func testRestoreReadsTheRelativePathsOfOlderLayouts() throws {
    let a = try folder("old-a", ["src/one.txt", "R.md"]), b = try folder("old-b", ["two.txt"]), loose = try folder("old-loose", ["n.txt"])
    var old = WorkspaceLayout()
    let preview = old.tree.split(1, .horizontal, kind: .preview), mate = old.tree.split(1, .horizontal, kind: .preview)
    old.tabs = ["src/one.txt", "../old-loose/n.txt"]; old.active = "src/one.txt"; old.recent = ["src/one.txt"]
    old.previews = [preview: "R.md", mate: loose + "/n.txt"]
    old.diffTabs = [WorkbenchDiffTab(path: "src/one.txt", staged: false, untracked: false)]
    // Older files do not say which previews are a Mate's.
    let url = try older([("old-a", a, old), ("old-b", b, WorkspaceLayout())], shown: "old-a", without: ["artifacts"])

    let got = try XCTUnwrap(WorkbenchState.restore(from: url))
    XCTAssertEqual(got.tabs, [a + "/src/one.txt", loose + "/n.txt"]); XCTAssertEqual(got.active, a + "/src/one.txt")
    XCTAssertEqual(got.recent, [a + "/src/one.txt"])
    XCTAssertEqual(got.previews, [preview: a + "/R.md", mate: loose + "/n.txt"]); XCTAssertEqual(got.artifacts, [mate])
    XCTAssertEqual(got.diffTabs.map(\.root), [a])
  }

  /// A `workspace.json` as Clair wrote it before ADR-0046: a layout per Project, and no pane knowing its folder.
  func older(_ projects: [(name: String, path: String, layout: WorkspaceLayout)], shown: String, without keys: [String] = []) throws -> URL {
    let layouts = try projects.map { p in
      var l = try JSONSerialization.jsonObject(with: JSONEncoder().encode(p.layout)) as! [String: Any]
      for k in ["homes"] + keys { l[k] = nil }
      return (p.name, l)
    }
    let json: [String: Any] = ["projects": projects.map { ["name": $0.name, "path": $0.path] }, "project": shown,
                               "layouts": Dictionary(uniqueKeysWithValues: layouts), "toggles": ["restoreLayout": true]]
    let url = tmp.appending(path: UUID().uuidString).appending(path: "workspace.json")
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONSerialization.data(withJSONObject: json).write(to: url)
    return url
  }

  /// ADR-0046: every Project's panes become one set. The shown Project's stay as they are, the others' come behind them,
  /// and no tab, terminal key, card or conversation is lost.
  func testEveryProjectsPanesBecomeOneSet() throws {
    let a = try folder("a", ["one.txt"]), b = try folder("b", ["two.txt", "R.md"])
    var la = WorkspaceLayout(), lb = WorkspaceLayout()
    la.tabs = ["one.txt"]; la.active = "one.txt"
    let shell = la.tree.split(1, .horizontal, kind: .terminal)
    lb.tabs = ["two.txt"]; lb.active = "two.txt"
    let agent = lb.tree.split(1, .horizontal, kind: .terminal), chat = lb.tree.split(agent, .vertical, kind: .chat)
    let preview = lb.tree.split(agent, .vertical, kind: .preview), mate = lb.tree.addBackground()
    _ = lb.tree.split(1, .vertical, kind: .graph)
    XCTAssertEqual(agent, shell, "the two Projects used the same ids")
    var launch = AgentLaunch(profile: "claude", cwd: b); launch.card = "/t/x.md"
    lb.launches = [agent: AgentLaunch(profile: "codex", cwd: b), mate: launch]
    lb.chats = [chat: "c-1"]; lb.previews = [preview: "R.md"]; lb.fontZoom = [agent: 3]
    lb.mateViews = ["/t/x.md": [.file("two.txt"), .terminal(agent), .preview(preview)]]
    let url = try older([("a", a, la), ("b", b, lb)], shown: "a"), before = try Data(contentsOf: url)

    var s = try XCTUnwrap(WorkbenchState.restore(from: url, scanFiles: false))
    XCTAssertEqual(s.project, "a"); XCTAssertEqual(s.active, a + "/one.txt")
    XCTAssertEqual(s.tabs, [a + "/one.txt", b + "/two.txt"])
    // On screen: a's editor and terminal, where they were.
    XCTAssertEqual(PaneTree.frames(s.tree.root).map(\.id).sorted(), PaneTree.frames(la.tree.root).map(\.id).sorted())
    XCTAssertEqual(s.tree.focused, la.tree.focused)
    let find = { (key: String) in s.homes.first { $0.value == key }?.key }
    XCTAssertEqual(find("\(a)#\(shell)"), shell)
    let codex = try XCTUnwrap(find("\(b)#\(agent)")), card = try XCTUnwrap(find("\(b)#\(mate)")), talk = try XCTUnwrap(find("\(b)#\(chat)"))
    XCTAssertEqual(s.launches[codex]?.profile, "codex"); XCTAssertEqual(s.fontZoom[codex], 3)
    XCTAssertEqual(s.launches[card]?.card, "/t/x.md"); XCTAssertTrue(s.tree.background.contains(card))
    XCTAssertEqual(s.chats, [talk: "c-1"])
    XCTAssertEqual(Array(s.previews.values), [b + "/R.md"])
    XCTAssertEqual(s.mateViews["/t/x.md"], [.file(b + "/two.txt"), .terminal(codex), .preview(s.previews.keys.first!)])
    XCTAssertFalse(s.tree.leaves.contains { $0.kind == .graph })
    XCTAssertEqual(s.terminal("\(b)#\(agent)")?.pane, codex); XCTAssertEqual(s.homeName(ofPane: codex), "b")
    XCTAssertEqual(Set(s.projects.map { "\($0.name) \($0.color ?? "")" }), ["a blue", "b green"], "the colours they showed")
    // A new terminal in b is none of the old ones.
    r.execute("project.switch", ["name": .string("b")], state: &s)
    let keys = Set(s.homes.values)
    guard case .pane(let new)? = r.execute("terminal.new", state: &s).success else { return XCTFail() }
    XCTAssertFalse(keys.contains(s.terminalKey(pane: new)))

    // The older file is kept once, before the first write over it.
    try s.save(to: url); try s.save(to: url)
    let kept = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path).filter { $0.hasPrefix("workspace.before-") }
    XCTAssertEqual(kept.count, 1)
    XCTAssertEqual(try Data(contentsOf: url.deletingLastPathComponent().appending(path: kept[0])), before)
    let again = try XCTUnwrap(WorkbenchState.restore(from: url, scanFiles: false))
    XCTAssertEqual(again.tree, s.tree); XCTAssertEqual(again.homes, s.homes); XCTAssertEqual(again.tabs, s.tabs); XCTAssertNil(again.migrated)
  }

  func testTheOlderFileIsNotWrittenOverWithoutACopy() throws {
    let a = try folder("a", ["one.txt"])
    let url = try older([("a", a, WorkspaceLayout())], shown: "a"), before = try Data(contentsOf: url)
    let s = try XCTUnwrap(WorkbenchState.restore(from: url, scanFiles: false))
    let dir = url.deletingLastPathComponent().path
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir) }
    XCTAssertThrowsError(try s.save(to: url))
    XCTAssertEqual(try Data(contentsOf: url), before)
  }

  func testDeferredRestoreDoesNotScanBeforeFirstFrame() throws {
    let a = try folder("deferred", ["src/one.txt", "two.txt"])
    var s = WorkbenchState()
    open(a, &s)
    r.execute("tab.open", ["path": .string("src/one.txt")], state: &s)
    let url = tmp.appending(path: "deferred.json")
    try s.save(to: url)

    var restored = try XCTUnwrap(WorkbenchState.restore(from: url, scanFiles: false))
    XCTAssertTrue(restored.files.isEmpty, "launch restore must not walk the Project or run git status")
    XCTAssertEqual(restored.tabs, [a + "/src/one.txt"], "tabs remain visible while the background scan starts")

    restored.applyDiskChange([], files: WorkbenchFiles.scan(a))
    XCTAssertEqual(restored.files.map(\.path), ["src/one.txt", "two.txt"])
    XCTAssertEqual(restored.expanded, [], "folders start closed")
    XCTAssertEqual(restored.active, a + "/src/one.txt")
  }

  func testInvalidTreeAndRestoreLayoutOff() throws {
    let a = try folder("a", ["f"])
    var s = WorkbenchState()
    open(a, &s)
    let url = tmp.appending(path: "ws.json")
    try s.save(to: url)
    var json = try String(contentsOf: url, encoding: .utf8)
    json = json.replacingOccurrences(of: "\"focused\":1", with: "\"focused\":99")  // focus points at no pane
    XCTAssertNotEqual(json, try String(contentsOf: url, encoding: .utf8))
    try Data(json.utf8).write(to: url)
    XCTAssertEqual(try XCTUnwrap(WorkbenchState.restore(from: url)).tree, PaneTree(single: .editor))

    r.execute("pane.splitRight", state: &s)
    r.execute("settings.set", ["key": .string("restoreLayout"), "value": .bool(false)], state: &s)
    try s.save(to: url)
    XCTAssertEqual(try XCTUnwrap(WorkbenchState.restore(from: url)).tree, PaneTree(single: .editor))
  }

  func testGitStatusBadges() throws {
    let a = try folder("g", ["tracked.txt", "old.txt"])
    func git(_ args: String...) throws {
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
      p.arguments = ["-C", a, "-c", "user.name=t", "-c", "user.email=t@t"] + args
      p.standardOutput = FileHandle.nullDevice
      try p.run(); p.waitUntilExit()
    }
    try git("init"); try git("add", "."); try git("commit", "-m", "i")
    try Data("y".utf8).write(to: URL(fileURLWithPath: a + "/tracked.txt"))
    try Data("n".utf8).write(to: URL(fileURLWithPath: a + "/new.txt"))
    try git("mv", "old.txt", "renamed.txt")
    try git("switch", "-qc", "feat/x"); XCTAssertEqual(WorkbenchGit.headBranch(a), "feat/x")
    let wt = tmp.appending(path: "g-wt").path
    try git("worktree", "add", "-q", wt, "-b", "side"); XCTAssertEqual(WorkbenchGit.headBranch(wt), "side")
    XCTAssertNil(WorkbenchGit.headBranch(tmp.path))
    let m = Dictionary(uniqueKeysWithValues: WorkbenchFiles.scan(a).map { ($0.path, $0.status) })
    XCTAssertEqual(m["tracked.txt"], "M"); XCTAssertEqual(m["new.txt"], "U"); XCTAssertEqual(m["renamed.txt"], "R")
  }

  /// A submodule (or nested repo) is one `ls-files` entry; its files must still show.
  func testScanIncludesSubmoduleFiles() throws {
    let a = try folder("sm", ["sub/lib.txt", "top.txt"])
    func git(_ dir: String, _ args: String...) throws {
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
      p.arguments = ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", "-c", "protocol.file.allow=always"] + args
      p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
      try p.run(); p.waitUntilExit()
    }
    try git(a + "/sub", "init", "-q"); try git(a + "/sub", "add", "."); try git(a + "/sub", "commit", "-q", "-m", "i")
    try git(a, "init", "-q"); try git(a, "submodule", "add", "-q", a + "/sub", "mod")
    try git(a, "add", "top.txt")
    let paths = WorkbenchFiles.scan(a).map(\.path)
    XCTAssertTrue(paths.contains("mod/lib.txt"), "\(paths)")
    XCTAssertTrue(paths.contains("top.txt"))
  }

  /// Gitignored files are listed with status `!`; an ignored folder is left out whole until it is opened.
  func testScanMarksGitIgnoredFiles() throws {
    let big = (0..<3).map { "huge/f\($0)" }
    let a = try folder("gi", [".gitignore", "big.bin", "src/main.swift", "src/.env"] + big)
    try Data("big.bin\n.env\nhuge/\n".utf8).write(to: URL(fileURLWithPath: a + "/.gitignore"))
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/git"); p.arguments = ["-C", a, "init", "-q"]
    try p.run(); p.waitUntilExit()
    let files = WorkbenchFiles.scan(a)
    XCTAssertEqual(files.map(\.path), ["src/.env", "src/main.swift", ".gitignore", "big.bin"])
    XCTAssertEqual(files.map(\.status), ["!", "U", "U", "!"])
    // The capped folder's events cannot change the tree, so the watcher drops them; a listed ignored file's still count.
    XCTAssertEqual(WorkbenchFiles.cappedIgnored(a), ["huge/"])
    let w = try XCTUnwrap(FileWatcher(root: a) { _ in })
    let real = URL(fileURLWithPath: a).resolvingSymlinksInPath().path
    let resolved = realpath(a, nil).map { p in defer { free(p) }; return String(cString: p) } ?? real
    XCTAssertNil(w.relative(resolved + "/huge/f1"))
    XCTAssertEqual(w.relative(resolved + "/big.bin"), "big.bin")
    XCTAssertEqual(w.relative(resolved + "/huge"), "huge", "the folder itself going away still rescans")
    XCTAssertEqual(WorkbenchFiles.cappedFolders(root: a, folders: []), ["huge"])
    // Opened in the explorer: listed whole on the next scan, and no longer capped.
    WorkbenchFiles.setOpened(["huge"], root: a, folders: [])
    defer { WorkbenchFiles.setOpened([], root: a, folders: []) }
    XCTAssertEqual(WorkbenchFiles.scan(a).filter { $0.path.hasPrefix("huge/") }.count, big.count)
    XCTAssertEqual(WorkbenchFiles.cappedIgnored(a), [])
  }

  func testAddToGitignoreAppendsAnchoredEscapedLine() throws {
    let a = try folder("gia", [".gitignore"])
    try Data("node_modules".utf8).write(to: URL(fileURLWithPath: a + "/.gitignore"))  // no trailing newline
    try WorkbenchFiles.addToGitignore("data", dir: true, root: a)
    try WorkbenchFiles.addToGitignore("src/a*[1].txt", dir: false, root: a)
    XCTAssertEqual(try String(contentsOfFile: a + "/.gitignore", encoding: .utf8), "node_modules\n/data/\n/src/a\\*\\[1].txt\n")
    let b = try folder("gib", ["x"])
    try WorkbenchFiles.addToGitignore("x", dir: false, root: b)
    XCTAssertEqual(try String(contentsOfFile: b + "/.gitignore", encoding: .utf8), "/x\n")
  }

  func testTreeOrderFoldersFirstThenNames() {
    let paths = ["b.txt", "Z/x.txt", "a/z.txt", "a/B/y.txt", "a/a.txt", "A.txt"]
    XCTAssertEqual(paths.sorted(by: WorkbenchFiles.treeOrder), ["a/B/y.txt", "a/a.txt", "a/z.txt", "Z/x.txt", "A.txt", "b.txt"])
  }

  func testSwitchBackReusesCachedTree() throws {
    let a = try folder("ca", ["f.txt"]), b = try folder("cb", ["g.txt"])
    var s = WorkbenchState()
    s.openProject(WorkbenchProject(name: "ca", path: a)); s.openProject(WorkbenchProject(name: "cb", path: b))
    try Data("n".utf8).write(to: URL(fileURLWithPath: a + "/late.txt"))
    s.switchProject(to: s.projects[0])
    XCTAssertEqual(s.files.map(\.path), ["f.txt"])  // cached; the GUI's background rescan picks up late.txt
  }

  func testRapidProjectAndPaneFocusSwitchingKeepsOneProjectIdentity() throws {
    let a = try folder("rapid-a", (0..<200).map { "src/a\($0).txt" })
    let b = try folder("rapid-b", (0..<200).map { "lib/b\($0).txt" })
    var s = WorkbenchState()
    open(a, &s)
    r.execute("tab.open", ["path": .string("src/a0.txt")], state: &s)
    r.execute("pane.splitRight", state: &s)
    open(b, &s)
    r.execute("tab.open", ["path": .string("lib/b0.txt")], state: &s)
    r.execute("pane.splitDown", state: &s)

    let started = ProcessInfo.processInfo.systemUptime
    for index in 0..<2_000 {
      let name = index.isMultiple(of: 2) ? "rapid-a" : "rapid-b"
      XCTAssertEqual(r.execute("project.switch", ["name": .string(name)], state: &s).success, .ok)
      XCTAssertEqual(r.execute("pane.focusNext", state: &s).success, .ok)
    }
    let elapsed = ProcessInfo.processInfo.systemUptime - started

    XCTAssertLessThan(elapsed, 1, "2,000 Project + pane focus transitions must stay far below one frame each")
    XCTAssertEqual(s.project, "rapid-b")
    XCTAssertEqual(s.active, b + "/lib/b0.txt")
    XCTAssertTrue(s.files.allSatisfy { $0.path.hasPrefix("lib/") }, "a stale Project tree must never cross into the active Project")
    XCTAssertTrue(s.tree.leaves.contains { $0.id == s.tree.focused })
  }

  func testDirectoriesStartFolded() throws {
    let dir = URL.temporaryDirectory.appending(path: "clair-fold-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: dir.appending(path: "a/b"), withIntermediateDirectories: true)
    try "x".write(to: dir.appending(path: "a/b/f.txt"), atomically: true, encoding: .utf8)
    try "x".write(to: dir.appending(path: "top.txt"), atomically: true, encoding: .utf8)
    var s = WorkbenchState()
    try CommandRegistry.workbench.execute("project.open", ["path": .string(dir.path)], state: &s).get()
    XCTAssertEqual(s.expanded, [])
    try CommandRegistry.workbench.execute("explorer.toggle", ["path": .string("a")], state: &s).get()
    XCTAssertEqual(s.expanded, ["a"], "opening a folder leaves its subfolders closed")
  }

  // `clair open --wait` polls file.isOpen: any open Project's tab counts, ad-hoc `../` tabs included.
  func testFileIsOpenAcrossProjectsAndAdHocTabs() throws {
    let a = try folder("wa", ["x.txt"]), b = try folder("wb", ["y.txt"]), loose = try folder("wloose", ["t.md"])
    var s = WorkbenchState()
    open(a, &s)
    r.execute("file.open", ["path": .string(a + "/x.txt")], state: &s)
    r.execute("file.open", ["path": .string(loose + "/t.md")], state: &s)  // ad-hoc tab in wa
    open(b, &s)  // switching away keeps wa's tabs open
    let isOpen = { (p: String, s: inout WorkbenchState) in self.r.execute("file.isOpen", ["path": .string(p)], state: &s).success }
    XCTAssertEqual(isOpen(a + "/x.txt", &s), .text("open"))
    XCTAssertEqual(isOpen(loose + "/t.md", &s), .text("open"))
    XCTAssertEqual(isOpen(b + "/y.txt", &s), .text("closed"))
  }

  // V11 `clair open`: the owning open Project wins (deepest root), else an ad-hoc tab in the active Project.
  func testFileOpenResolvesOwnerElseAdHocTab() throws {
    let outer = try folder("outer", ["a.txt", "inner/b.txt"]), inner = outer + "/inner"
    var s = WorkbenchState()
    open(outer, &s); open(inner, &s); open(outer, &s)
    XCTAssertEqual(r.execute("file.open", ["path": .string(inner + "/b.txt")], state: &s).success, .ok)
    XCTAssertEqual(s.project, "outer"); XCTAssertEqual(s.active, inner + "/b.txt")  // the left stays
    r.execute("file.open", ["path": .string(outer + "/a.txt"), "line": .int(3)], state: &s)
    XCTAssertEqual(s.project, "outer"); XCTAssertEqual(s.active, outer + "/a.txt"); XCTAssertEqual(s.projects.count, 2)

    let repo = try folder("repo", ["src/m.swift", ".git/HEAD"])
    r.execute("file.open", ["path": .string(repo + "/src/m.swift")], state: &s)
    XCTAssertEqual(s.projects.count, 2); XCTAssertEqual(s.project, "outer")  // another repo: an ad-hoc tab, no new Project
    XCTAssertEqual(s.active, repo + "/src/m.swift")

    let loose = try folder("loose/deep", ["n.txt"])
    r.execute("file.open", ["path": .string(loose + "/n.txt")], state: &s)
    XCTAssertEqual(s.projects.count, 2); XCTAssertEqual(s.active, loose + "/n.txt")

    let skipped = try folder("outer/node_modules", ["p.js"])
    r.execute("file.open", ["path": .string(skipped + "/p.js")], state: &s)  // not in the scan, still opens
    XCTAssertEqual(s.project, "outer"); XCTAssertEqual(s.active, skipped + "/p.js")
  }

  // An emptied managed worktree Project closes when the user switches away; one with a tab stays.
  func testIdleWorktreeProjectClosesOnSwitch() throws {
    let a = try folder("ia", ["x.txt"]), wt = try folder("iwt", ["y.txt"])
    var s = WorkbenchState()
    open(a, &s)
    s.openProject(WorkbenchProject(name: "iwt", path: wt, origin: a, branch: "todo-x"))
    r.execute("file.open", ["path": .string(wt + "/y.txt")], state: &s)
    open(a, &s)
    XCTAssertEqual(s.projects.count, 2, "a worktree with a tab stays")
    s.switchProject(to: s.projects[1]); s.tabs = [a + "/x.txt"]
    open(a, &s)
    XCTAssertEqual(s.projects.map(\.name), ["ia"]); XCTAssertNil(s.explorers["iwt"])
  }

  // Ad-hoc: outside every open Project and Git repository → a tab at the end of the active Project.
  func testAdhocFileOpensAsLastTabOfActiveProject() throws {
    let owned = try folder("owned", ["a.txt"]), loose = try folder("aloose/deep", ["n.txt"])
    var s = WorkbenchState()
    open(owned, &s)
    r.execute("file.open", ["path": .string(owned + "/a.txt")], state: &s)
    XCTAssertEqual(r.execute("file.open", ["path": .string(loose + "/n.txt")], state: &s).success, .ok)
    XCTAssertEqual(s.projects.count, 1); XCTAssertEqual(s.project, "owned")
    XCTAssertEqual(s.tabs, [owned + "/a.txt", loose + "/n.txt"]); XCTAssertEqual(s.active, loose + "/n.txt")
    XCTAssertFalse(s.files.contains { $0.path.hasPrefix("..") })
  }

  func testFileOpenRejectsBadInput() throws {
    let a = try folder("a", ["f"])
    var s = WorkbenchState()
    for bad in [a, a + "/missing", "f"] {
      XCTAssertEqual(r.execute("file.open", ["path": .string(bad)], state: &s).failure?.code, .preconditionFailed, bad)
    }
    XCTAssertEqual(r.execute("file.open", ["path": .string(a + "/f"), "line": .int(0)], state: &s).failure?.code, .preconditionFailed)
    XCTAssertTrue(r.commands.first { $0.id == "file.open" }!.aiAvailable)
    XCTAssertTrue(s.projects.isEmpty)
  }

  func testShortcutAssignmentConflictClearAndPersistence() throws {
    var s = WorkbenchState()
    let set = { (c: String, k: String, s: inout WorkbenchState) in self.r.execute("shortcut.set", ["command": .string(c), "shortcut": .string(k)], state: &s) }
    XCTAssertEqual(set("pane.close", "⇧⌘x", &s).success, .ok)  // canonicalized
    XCTAssertEqual(s.shortcuts["pane.close"], "⌘⇧X")
    XCTAssertEqual(s.shortcut(for: r.commands.first { $0.id == "pane.close" }!), "⌘⇧X")
    XCTAssertEqual(set("pane.equalize", "⌘⇧X", &s).failure?.code, .preconditionFailed)  // taken
    XCTAssertEqual(set("pane.equalize", "⌃⌘W", &s).success, .ok)  // pane.close's old default is free now
    XCTAssertEqual(set("pane.equalize", "X", &s).failure?.code, .invalidInput)  // bare key
    XCTAssertEqual(set("pane.equalize", "⇧X", &s).failure?.code, .invalidInput)  // shift-only
    XCTAssertEqual(set("pane.equalize", "⌘⌘X", &s).failure?.code, .invalidInput)
    XCTAssertEqual(set("nope", "⌘X", &s).failure?.code, .invalidInput)
    XCTAssertEqual(set("tab.open", "⌘X", &s).failure?.code, .preconditionFailed)  // needs arguments
    XCTAssertEqual(set("file.save", "", &s).success, .ok)  // unassign a default
    XCTAssertNil(s.shortcut(for: r.commands.first { $0.id == "file.save" }!))
    XCTAssertFalse(r.commands.first { $0.id == "shortcut.set" }!.aiAvailable)
    let hint = r.paletteItems(.commands, query: "close pane", state: s).first?.hint
    XCTAssertEqual(hint, "⌘⇧X")

    let a = try folder("a", ["f"])
    open(a, &s)
    let url = tmp.appending(path: "ws.json")
    try s.save(to: url)
    let got = try XCTUnwrap(WorkbenchState.restore(from: url))
    XCTAssertEqual(got.shortcuts, s.shortcuts)
  }
}

/// `project.close` removes a Project, moving off it first and never losing unsaved work.
final class ProjectCloseTests: XCTestCase {
  func testCloseSwitchesAwayAndKeepsWhatIsOpen() throws {
    let r = CommandRegistry.workbench
    var s = WorkbenchState()
    s.openProject(WorkbenchProject(name: "a", path: "/tmp/a"), scanFiles: false)
    s.openProject(WorkbenchProject(name: "b", path: "/tmp/b"), scanFiles: false)
    XCTAssertEqual(s.project, "b")
    s.tabs = ["/tmp/b/x.go"]; s.active = "/tmp/b/x.go"; s.dirty = ["/tmp/b/x.go"]
    guard case .pane(let shell) = try r.execute("terminal.new", state: &s).get() else { return XCTFail() }
    XCTAssertThrowsError(try r.execute("project.close", ["name": .string("b")], state: &s).get(), "its shell would be left without a folder")
    try r.execute("pane.focus", ["id": .int(shell)], state: &s).get(); try r.execute("pane.close", state: &s).get()
    _ = try r.execute("project.close", ["name": .string("b")], state: &s).get()
    XCTAssertEqual(s.projects.map(\.name), ["a"])
    XCTAssertEqual(s.project, "a")
    XCTAssertNil(s.explorers["b"])
    XCTAssertEqual(s.tabs, ["/tmp/b/x.go"]); XCTAssertEqual(s.dirty, ["/tmp/b/x.go"], "unsaved work stays open")
    XCTAssertThrowsError(try r.execute("project.close", ["name": .string("a")], state: &s).get())
  }
}

/// A Project's name and colour survive switching and a restore.
final class ProjectChromeTests: XCTestCase {
  func testRenameColorPersist() throws {
    let r = CommandRegistry.workbench
    let tmp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let a = tmp.appending(path: "a").path, b = tmp.appending(path: "b").path
    try FileManager.default.createDirectory(atPath: a, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(atPath: b, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }
    var s = WorkbenchState()
    s.openProject(WorkbenchProject(name: "a", path: WorkbenchProject.normalized(a)!), scanFiles: false)
    s.openProject(WorkbenchProject(name: "b", path: WorkbenchProject.normalized(b)!), scanFiles: false)
    _ = try r.execute("project.rename", ["name": .string("a"), "label": .string(" API ")], state: &s).get()
    _ = try r.execute("project.setColor", ["name": .string("a"), "color": .string("purple")], state: &s).get()
    XCTAssertThrowsError(try r.execute("project.setColor", ["name": .string("a"), "color": .string("pink")], state: &s).get())
    XCTAssertThrowsError(try r.execute("project.setColor", ["name": .string("a"), "color": .string("#12345")], state: &s).get())
    _ = try r.execute("project.setColor", ["name": .string("a"), "color": .string("#1a2B3c")], state: &s).get()
    _ = try r.execute("project.setColor", ["name": .string("a"), "color": .string("purple")], state: &s).get()
    _ = try r.execute("project.switch", ["name": .string("a")], state: &s).get()
    _ = try r.execute("project.switch", ["name": .string("b")], state: &s).get()
    let url = tmp.appending(path: "ws.json")
    try s.save(to: url)
    let got = try XCTUnwrap(WorkbenchState.restore(from: url, scanFiles: false))
    XCTAssertEqual(got.projects.map(\.name), ["a", "b"])
    XCTAssertEqual(got.projects[0].displayName, "API")
    XCTAssertEqual(got.projects[0].color, "purple")
    _ = try r.execute("project.rename", ["name": .string("a"), "label": .string("")], state: &s).get()
    XCTAssertEqual(s.projects[0].displayName, "a")
  }
}

/// An added folder's files join the Project under their root-relative path, so `root + "/" + rel` reads them.
final class ProjectFolderTests: XCTestCase {
  func testAddScanRemoveRestore() throws {
    XCTAssertEqual(WorkbenchFiles.relative("/w/docs", from: "/w/app"), "../docs")
    XCTAssertEqual(WorkbenchFiles.relative("/x/y", from: "/w/app"), "../../x/y")
    let r = CommandRegistry.workbench
    let tmp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    for d in ["app", "docs", "app/sub"] { try FileManager.default.createDirectory(at: tmp.appending(path: d), withIntermediateDirectories: true) }
    try "a".write(to: tmp.appending(path: "app/main.go"), atomically: true, encoding: .utf8)
    try "d".write(to: tmp.appending(path: "docs/readme.md"), atomically: true, encoding: .utf8)
    let app = WorkbenchProject.normalized(tmp.appending(path: "app").path)!
    let docs = WorkbenchProject.normalized(tmp.appending(path: "docs").path)!
    var s = WorkbenchState()
    s.openProject(WorkbenchProject(name: "app", path: app), scanFiles: false)
    XCTAssertThrowsError(try r.execute("project.addFolder", ["name": .string("app"), "path": .string(app + "/sub")], state: &s).get())
    _ = try r.execute("project.addFolder", ["name": .string("app"), "path": .string(docs)], state: &s).get()
    XCTAssertThrowsError(try r.execute("project.addFolder", ["name": .string("app"), "path": .string(docs)], state: &s).get())
    let files = WorkbenchFiles.scan(app, folders: s.projects[0].folders!).map(\.path)
    XCTAssertEqual(files, ["main.go", "../docs/readme.md"])
    XCTAssertEqual(try String(contentsOfFile: app + "/" + files[1], encoding: .utf8), "d")
    s.files = files.map { WorkbenchFile(path: $0, status: nil) }
    _ = try r.execute("tab.open", ["path": .string(files[1])], state: &s).get()
    let url = tmp.appending(path: "ws.json")
    try s.save(to: url)
    XCTAssertEqual(WorkbenchState.restore(from: url, scanFiles: true)?.projects[0].folders, [docs])
    _ = try r.execute("project.removeFolder", ["name": .string("app"), "path": .string(docs)], state: &s).get()
    XCTAssertEqual(s.files.map(\.path), ["main.go"])
    XCTAssertEqual(s.tabs, [docs + "/readme.md"], "an open file stays open")
  }
}
