import XCTest

@testable import ClairWorkspace

final class ClairTodoTests: XCTestCase {
  func testShippedSkillMatchesRepoSkill() throws {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../.agents/skills/clair-todo/SKILL.md")
    XCTAssertEqual(ClairTodoSkill.markdown, try String(contentsOf: repo, encoding: .utf8))
  }

  func testParseAndSort() throws {
    let home = URL.temporaryDirectory.appending(path: "clair-todo-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let dir = ClairTodo.dir(home: home)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try "---\ntitle: \"Low\"\npriority: 3\n---\nbody".write(to: dir.appending(path: "a.md"), atomically: true, encoding: .utf8)
    try "---\ntitle: High later\npriority: 1  # high\ndue: 2026-11-02\n---\n".write(to: dir.appending(path: "b.md"), atomically: true, encoding: .utf8)
    try "---\ntitle: High soon\npriority: 1\ndue: 2026-10-30\n---\n".write(to: dir.appending(path: "c.md"), atomically: true, encoding: .utf8)
    try "---\ntitle: Done\npriority: 1\ndone: true\n---\n".write(to: dir.appending(path: "d.md"), atomically: true, encoding: .utf8)
    try "no front matter".write(to: dir.appending(path: "plain.md"), atomically: true, encoding: .utf8)
    XCTAssertEqual(ClairTodo.list(home: home).map(\.title), ["High soon", "High later", "plain", "Low", "Done"])
    XCTAssertEqual(ClairTodo.list(home: home)[1].priority, 1)
  }
}

final class ClairTodoWriteTests: XCTestCase {
  func testCardKeysRoundTrip() {
    let t = ClairTodo.parse(path: "/t.md", text: "---\ntitle: x\nsession: s1\npr: \"https://g/p#1\"\nkr: K1\n---\nbody")
    XCTAssertEqual([t.session, t.pr], ["s1", "https://g/p#1"])
    XCTAssertEqual(t.extra, ["kr": "K1"])
    let again = ClairTodo.parse(path: "/t.md", text: t.with { $0.session = nil; $0.note = "n" }.render(onto: "---\nsession: s1\nkr: K1\n---\nbody"))
    XCTAssertNil(again.session); XCTAssertEqual(again.note, "n"); XCTAssertEqual(again.pr, "https://g/p#1"); XCTAssertEqual(again.extra, ["kr": "K1"])
    XCTAssertNil(ClairTodo.invalid(priority: nil, due: nil, result: "ok"))
    XCTAssertNotNil(ClairTodo.invalid(priority: nil, due: nil, result: "maybe"))
  }

  func testSaveKeepsBodyAndUnknownKeys() throws {
    let home = URL.temporaryDirectory.appending(path: "clair-todo-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    var t = ClairTodo(path: ClairTodo.newPath(title: "a/b: \"c\"", home: home), title: "a/b: \"c\" #x", priority: 1, due: "2026-10-30", done: false)
    XCTAssertTrue(t.path.hasSuffix("/a-b-c.md"))
    try t.save()
    try (String(contentsOf: URL(fileURLWithPath: t.path), encoding: .utf8) + "body\n").write(toFile: t.path, atomically: true, encoding: .utf8)
    XCTAssertEqual(ClairTodo.list(home: home), [t.with { $0.title = "a/b: 'c' #x" }])
    t.done = true; t.due = nil
    var text = try String(contentsOfFile: t.path, encoding: .utf8).replacingOccurrences(of: "done: false", with: "done: false\nowner: me")
    try text.write(toFile: t.path, atomically: true, encoding: .utf8)
    try t.save()
    text = try String(contentsOfFile: t.path, encoding: .utf8)
    XCTAssertTrue(text.hasSuffix("owner: me\n---\nbody\n"))
    XCTAssertFalse(text.contains("due:"))
    XCTAssertEqual(ClairTodo.list(home: home).first?.done, true)
    XCTAssertTrue(ClairTodo.newPath(title: "a/b: \"c\"", home: home).hasSuffix("/a-b-c-2.md"))
  }

  func testNewPathIsTypeable() throws {
    let home = URL.temporaryDirectory.appending(path: "clair-todo-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    XCTAssertTrue(ClairTodo.newPath(title: "Mate の HTML を作る, CSV も", home: home).hasSuffix("/mate-html-csv.md"))
    let dated = ClairTodo.newPath(title: "数独- 選択マスの効いてる範囲をハイライト", home: home)
    XCTAssertNotNil(dated.range(of: #"/\d{4}-\d{2}-\d{2}\.md$"#, options: .regularExpression))
    // A card folder left behind by a deleted card is not handed to the next card.
    try FileManager.default.createDirectory(atPath: (dated as NSString).deletingPathExtension, withIntermediateDirectories: true)
    XCTAssertEqual(ClairTodo.newPath(title: "数独", home: home), (dated as NSString).deletingPathExtension + "-2.md")
  }
}


final class ClairTodoCommandTests: XCTestCase {
  func testUpdateKeepsUnknownKeysAndAppendsBody() throws {
    let home = URL.temporaryDirectory.appending(path: "clair-todo-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let path = ClairTodo.newPath(title: "KR work", home: home)
    try ClairTodo(path: path, title: "KR work").save(appendBody: "context")
    try "---\ntitle: KR work\npriority: 2\nkr: KR1\ndone: false\n---\ncontext\n".write(toFile: path, atomically: true, encoding: .utf8)
    XCTAssertTrue(ClairTodo.isTodoFile(path, home: home))
    let t = ClairTodo.parse(path: path, text: try String(contentsOfFile: path, encoding: .utf8))
    XCTAssertEqual(t.extra, ["kr": "KR1"])
    try t.with { $0.done = true }.save(appendBody: "result: shipped")
    let text = try String(contentsOfFile: path, encoding: .utf8)
    XCTAssertTrue(text.contains("kr: KR1") && text.contains("done: true"))
    XCTAssertTrue(text.hasSuffix("context\nresult: shipped\n"))
    XCTAssertEqual(ClairTodo.parse(path: path, text: text).json["kr"] as? String, "KR1")
  }

  func testMultilineTitleKeepsFrontMatter() {
    let old = "---\ntitle: a\npriority: 1\nkr: KR1\ndone: false\n---\nbody\n"
    let t = ClairTodo.parse(path: "/x.md", text: old).with { $0.title = "x\n---\nfoo" }
    let back = ClairTodo.parse(path: "/x.md", text: t.render(onto: old))
    XCTAssertEqual(back.title, "x --- foo")
    XCTAssertEqual(back.priority, 1)
    XCTAssertEqual(back.extra, ["kr": "KR1"])
  }

  func testInvalidValuesAndPaths() throws {
    XCTAssertNil(ClairTodo.invalid(priority: 1, due: "2026-11-05"))
    XCTAssertNil(ClairTodo.invalid(priority: nil, due: ""))
    XCTAssertNotNil(ClairTodo.invalid(priority: 4, due: nil))
    XCTAssertNotNil(ClairTodo.invalid(priority: nil, due: "2026-13-01"))
    XCTAssertNotNil(ClairTodo.invalid(priority: nil, due: "11/05"))
    let home = URL.temporaryDirectory
    XCTAssertFalse(ClairTodo.isTodoFile(ClairTodo.dir(home: home).path + "/../x.md", home: home))
    XCTAssertFalse(ClairTodo.isTodoFile("/etc/hosts", home: home))
  }

  /// 2026-12-24: a TODO is a request not started yet. It waits in 「後で見る」, and finishing it takes it out of there.
  func testAnAddedTodoWaitsInLaterUntilItIsDone() {
    func card(_ t: ClairTodo) -> TodoBoardCard { TodoBoardCard(todo: t, project: t.project, pane: nil, state: t.done ? .done : .idle) }
    let new = ClairTodo.forLater(path: "/t/a.md", title: "a", project: nil)
    let t = ClairTodo.parse(path: new.path, text: new.render(onto: ""))
    XCTAssertEqual(t.project, ClairTodo.noProject, "or the first words could not start it")
    XCTAssertEqual(Mate.visible([card(t)], query: "").count, 1)
    XCTAssertNotNil(Mate.aside(card(t), moved: nil))

    let done = t.with { $0.finish(true) }
    XCTAssertTrue(done.done && done.archived && done.later == nil)
    let open = done.with { $0.finish(false) }
    XCTAssertTrue(!open.done && !open.archived, "opened again, it is in the list")
    // One a Mate worked on is done in the list, where its thread is read, and leaves with the other done ones.
    let worked = t.with { $0.agent = "/p#1"; $0.finish(true) }
    XCTAssertFalse(worked.archived)
    XCTAssertNil(Mate.aside(card(worked), moved: nil))
  }

  func testAnAddedTodoTakesItsCallersProject() throws {
    let dir = URL.temporaryDirectory.appending(path: "clair-add-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    var s = WorkbenchState()
    try CommandRegistry.workbench.execute("project.open", ["path": .string(dir.path)], state: &s).get()
    s.tree = PaneTree()
    s.chats[1] = "abc"
    let key = WorkbenchState.chatKey("abc")
    let sent = WorkbenchIPCRequest(command: "todo.add", input: ["title": .string("x"), "parent": .string("forged")], caller: key).callerAsParent()
    XCTAssertEqual(sent.input["parent"], .string(key))
    XCTAssertEqual(s.callerProject(key), dir.lastPathComponent)
    XCTAssertNil(s.callerProject(nil))
    XCTAssertNil(s.callerProject("chat:gone"))
  }

  func testCommandsRejectInvalidInputWithoutWriting() {
    let r = CommandRegistry.workbench
    var s = WorkbenchState()
    for (id, input) in [("todo.add", ["title": CommandArg.string("x"), "priority": .int(9)]),
                        ("todo.add", ["title": .string("x"), "due": .string("tomorrow")]),
                        ("todo.update", ["path": .string("/etc/hosts"), "done": .bool(true)])] {
      if case .success = r.execute(id, input, state: &s) { XCTFail("\(id) \(input) passed") }
    }
  }
}

final class ClairTodoModelTests: XCTestCase {
  func testModelGoesOnTheCommand() {
    var l = AgentLaunch(profile: "claude", cwd: "/tmp", opening: "hi"); l.model = "sonnet"
    XCTAssertTrue(l.command.hasPrefix("claude --model 'sonnet' "), l.command)
  }
}
