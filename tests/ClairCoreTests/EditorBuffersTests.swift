#if os(macOS)
  import XCTest

  @testable import ClairAppKit
  @testable import ClairEditorCore
  @testable import ClairWorkspace

  private final class BlockingFileScanner: @unchecked Sendable {
    private let lock = NSLock()
    private var armed = false
    let started = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)

    func arm() { lock.withLock { armed = true } }
    func waitUntilStarted() -> Bool { started.wait(timeout: .now() + 3) == .success }

    func scan(_ root: String) -> [WorkbenchFile] {
      let shouldBlock = lock.withLock {
        defer { armed = false }
        return armed
      }
      if shouldBlock {
        started.signal()
        release.wait()
      }
      return WorkbenchFiles.scan(root)
    }
  }

  @MainActor final class EditorBuffersTests: XCTestCase {
    func testWindowRestartKeepsWorkbenchOwnerAndEditorBuffers() throws {
      let store = ClairWorkbenchStore(persistAt: nil)
      let buffers = store.buffers
      let project = store.state.project
      XCTAssertEqual(try store.run("window.restart").get(), .ok)
      XCTAssertEqual(store.windowGeneration, 1)
      XCTAssertTrue(store.buffers === buffers)
      XCTAssertEqual(store.state.project, project)
    }

    func testMatePreviewsShowOnlyWithTheirThread() {
      let store = ClairWorkbenchStore(persistAt: nil)
      store.openConciergePreview("/t/a/plan.md", card: "/t/a.md")
      XCTAssertEqual(store.conciergeFile?.path, "/t/a/plan.md")
      // Another thread: its preview leaves the column.
      store.conciergeCard = "/t/b.md"
      XCTAssertNil(store.conciergeFile)
      store.openConciergePreview("/t/b/page.html", card: "/t/b.md")
      store.openConciergePreview("/t/b/next.html", card: "/t/b.md")
      XCTAssertEqual(store.conciergeFile?.path, "/t/b/next.html")
    }

    func testMateColumnSplitsLikeTheIDE() {
      let store = ClairWorkbenchStore(persistAt: nil)
      store.conciergeShown = true
      store.conciergeCard = "/t/a.md"
      store.openConciergePreview("/t/a/plan.md", card: "/t/a.md")
      let shown = { PaneTree.frames(store.conciergeShownTree!.root).map { store.conciergeItems[$0.id]!.path } }
      // ⌘J stacks the shell onto the preview; ⌘D puts another right of it, ⌘⇧D one below that, ⌃⌘D stacks one there.
      _ = store.run("terminal.show")
      XCTAssertEqual(store.conciergeFile, ClairWorkbenchStore.conciergeShell)
      XCTAssertEqual(shown(), ["concierge-scratch"])
      _ = store.run("pane.splitRight")
      _ = store.run("pane.splitDown")
      _ = store.run("pane.splitStacked")
      XCTAssertEqual(shown(), ["concierge-scratch", "concierge-scratch-2", "concierge-scratch-4"])
      XCTAssertEqual(store.conciergeFile?.path, "concierge-scratch-4")
      guard case .split(.horizontal, _, _, .split(.vertical, _, _, .stack)) = store.conciergeTree!.root else {
        return XCTFail("\(store.conciergeTree!.root)")
      }
      // ⌥⌘→ cycles the focused stack, wrapping; the pane focus keys move between panes.
      _ = store.run("pane.stackNext")
      XCTAssertEqual(store.conciergeFile?.path, "concierge-scratch-3")
      _ = store.run("tab.next")
      XCTAssertEqual(store.conciergeFile?.path, "concierge-scratch-4")
      _ = store.run("pane.focusNext")
      XCTAssertEqual(store.conciergeFile?.path, "concierge-scratch")
      // A thread's preview opens stacked onto the focused pane; another thread takes it away, and the pane keeps the focus.
      store.openConciergePreview("/t/a/more.md", card: "/t/a.md")
      XCTAssertEqual(shown().first, "/t/a/more.md")
      store.conciergeCard = "/t/b.md"
      XCTAssertEqual(store.conciergeFile?.path, "concierge-scratch")
      // ⌘J with a shell in front hides the column and brings it back; the panes stay.
      _ = store.run("terminal.show")
      XCTAssertNil(store.conciergeShownTree)
      _ = store.run("terminal.show")
      XCTAssertEqual(store.conciergeFile?.path, "concierge-scratch")
      // A header dragged beside another pane moves there.
      let two = store.conciergeItems.first { $0.value.path == "concierge-scratch-2" }!.key
      let one = store.conciergeItems.first { $0.value.path == "concierge-scratch" }!.key
      store.moveConcierge(two, to: one, .bottom)
      XCTAssertEqual(shown(), ["concierge-scratch", "concierge-scratch-2", "concierge-scratch-4"])
      XCTAssertEqual(store.conciergeFile?.path, "concierge-scratch-2")
      // ⌘W closes the focused pane; a freed key is taken by the next split; the last close empties the column.
      _ = store.run("pane.close")
      _ = store.run("pane.splitRight")
      XCTAssertEqual(store.conciergeFile?.path, "concierge-scratch-2")
      for _ in 0..<4 { _ = store.run("pane.close") }
      XCTAssertNil(store.conciergeShownTree)
      XCTAssertTrue(store.conciergeItems.isEmpty)
      // The thread's previews come back with it.
      store.conciergeCard = "/t/a.md"
      XCTAssertEqual(Set(store.conciergeItems.values.map(\.path)), ["/t/a/plan.md", "/t/a/more.md"])
    }

    func testAMatesOpenShowsInItsThreadNotTheIDE() throws {
      let a = try root(["page.html": Data("<p>".utf8)])
      let store = ClairWorkbenchStore(persistAt: nil)
      var card = ClairTodo(path: "/t/a.md", title: "a")
      card.mate = true
      card.agent = "/r#3"
      let tabs = store.state.tabs
      // Another thread is open: the preview waits for its own, and nothing opens in the IDE.
      store.conciergeCard = "/t/b.md"
      XCTAssertTrue(store.openFromMate("file.preview", ["path": .string(a + "/page.html")], caller: "/r#3", todos: [card]))
      XCTAssertNil(store.conciergeFile)
      XCTAssertEqual(store.state.tabs, tabs)
      store.conciergeCard = "/t/a.md"
      XCTAssertEqual(store.conciergeFile?.path, a + "/page.html")
      // Not a Mate's agent, or `clair open --wait`: the command runs as usual.
      XCTAssertFalse(store.openFromMate("file.open", ["path": .string(a + "/page.html")], caller: "/r#4", todos: [card]))
      XCTAssertFalse(store.openFromMate("file.open", ["path": .string(a + "/page.html"), "wait": .bool(true)], caller: "/r#3", todos: [card]))
      // Closed, it does not come back with the thread.
      store.closeConciergeFile()
      store.conciergeCard = "/t/b.md"
      store.conciergeCard = "/t/a.md"
      XCTAssertNil(store.conciergeFile)
    }

    func testAMatesFileSwitchesBetweenPreviewAndEditorInItsOwnTab() throws {
      let a = try root(["q.sql": Data("select 1".utf8)])
      let store = ClairWorkbenchStore(persistAt: nil)
      _ = store.run("project.open", ["path": .string(a)])
      var card = ClairTodo(path: "/t/a.md", title: "a")
      card.mate = true
      card.agent = "/r#3"
      store.conciergeShown = true
      store.conciergeCard = "/t/a.md"
      let q = a + "/q.sql"
      // The Mate's `file.open` wants it written in: the editor, as one tab.
      XCTAssertTrue(store.openFromMate("file.open", ["path": .string(q)], caller: "/r#3", todos: [card]))
      XCTAssertEqual(store.conciergeItems.values.map(\.editing), [true])
      XCTAssertTrue(store.isActive(try XCTUnwrap(store.conciergeFile)))
      XCTAssertTrue(store.conciergeHoldsActive)
      // Switched to how it reads in the same tab; opening it from the thread again keeps that.
      store.showMatePreview(q, card: "/t/a.md", editing: false)
      store.openConciergePreview(q, card: "/t/a.md")
      XCTAssertEqual(store.conciergeItems.values.map(\.preview), [true])
      store.showMatePreview(q, card: "/t/a.md", editing: true)
      XCTAssertEqual(store.conciergeItems.values.map(\.editing), [true])
      XCTAssertEqual(store.conciergeFile?.editing, true)
      // Another thread does not show it.
      store.conciergeCard = "/t/b.md"
      XCTAssertNil(store.conciergeFile)
    }

    func testMateScreenFilesLeaveTheIDEWithTheScreen() throws {
      let a = try root(["kept.md": Data("k".utf8), "mate.md": Data("m".utf8)])
      let b = try root(["other.md": Data("o".utf8)])
      let store = ClairWorkbenchStore(persistAt: nil)
      for r in [b, a] { _ = store.run("project.open", ["path": .string(r)]) }
      _ = store.run("file.open", ["path": .string(a + "/kept.md")])
      store.conciergeShown = true
      _ = store.run("file.open", ["path": .string(a + "/kept.md")])
      _ = store.run("file.open", ["path": .string(a + "/mate.md")])
      _ = store.run("file.open", ["path": .string(b + "/other.md")])
      _ = store.run("file.open", ["path": .string(a + "/mate.md")])
      // Leaving: only what the column opened goes, in the current Project and in the one behind it.
      store.conciergeShown = false
      let tabs = store.state.layouts.mapValues(\.tabs).merging([store.state.project: store.state.tabs]) { $1 }
      XCTAssertEqual(tabs.values.flatMap { $0 }.filter { $0.hasSuffix(".md") }, ["kept.md"])
      XCTAssertFalse(store.state.closedTabs.contains { $0.tab == .file("mate.md") })
      // Coming back opens the shown file again.
      store.conciergeShown = true
      XCTAssertEqual(store.state.active, "mate.md")
    }

    // The store seeds its first project from the launch directory; keep that off the (large) repo root.
    override func setUp() {
      super.setUp()
      let seed = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try? FileManager.default.createDirectory(at: seed, withIntermediateDirectories: true)
      setenv("CLAIR_PROJECT_ROOT", seed.path, 1)
    }

    private func root(_ files: [String: Data]) throws -> String {
      let d = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
      for (n, data) in files { try data.write(to: d.appending(path: n)) }
      return d.path
    }

    private func waitUntil(
      timeout: Duration = .seconds(3), _ condition: @escaping @MainActor () -> Bool
    ) async -> Bool {
      let clock = ContinuousClock()
      let deadline = clock.now.advanced(by: timeout)
      while clock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
      }
      return condition()
    }

    private func openWatchedProject(_ root: String, in store: ClairWorkbenchStore) async throws {
      _ = try store.run("project.open", ["path": .string(root)]).get()
      let loaded = await waitUntil { store.state.files.contains { $0.path == "a.txt" } }
      XCTAssertTrue(loaded)
    }

    func testDiffSaveTargetsSelectedFileInsteadOfActiveTab() async throws {
      let path = try root(["a.txt": Data("active".utf8), "b.txt": Data("change".utf8)])
      defer { try? FileManager.default.removeItem(atPath: path) }
      let store = ClairWorkbenchStore(persistAt: nil)
      store.state.openProject(WorkbenchProject(name: "fixture", path: path))
      store.state.openTab("a.txt")
      guard case .ready(let manager) = store.buffers.load("b.txt", root: path) else { return XCTFail("load") }
      _ = try manager.apply([TextEdit(range: TextUTF8Range(UTF8Offset(6), UTF8Offset(6)), replacement: "d")])
      store.edited("b.txt")

      let saved = await store.saveFile("b.txt")
      XCTAssertTrue(saved)
      XCTAssertEqual(try String(contentsOfFile: path + "/a.txt", encoding: .utf8), "active")
      XCTAssertEqual(try String(contentsOfFile: path + "/b.txt", encoding: .utf8), "changed")
      XCTAssertFalse(store.state.dirty.contains("b.txt"))
    }

    func testCommandWClosesActiveFileAndSelectsAnother() throws {
      let path = try root(["a.txt": Data("a".utf8), "b.txt": Data("b".utf8)])
      let store = ClairWorkbenchStore(persistAt: nil)
      store.state.choices["projectLayout"] = "空"
      _ = try store.run("project.open", ["path": .string(path)]).get()
      _ = try store.run("file.open", ["path": .string(path + "/a.txt")]).get()
      _ = try store.run("file.open", ["path": .string(path + "/b.txt")]).get()
      let editorID = store.state.tree.leaves.first!.id
      store.performFromUI("pane.close")
      XCTAssertEqual(store.state.active, "a.txt")
      XCTAssertEqual(store.state.tabs, ["a.txt"])
      XCTAssertEqual(store.state.tree.leaves.first?.id, editorID)
      XCTAssertEqual(store.state.tree.leaves.first?.kind, .editor)
    }

    // A file outside the Project is never watched: reopening it must still show what is on disk, unless it is dirty.
    func testReopenRereadsUnwatchedFileChangedOnDisk() throws {
      let path = try root(["a.txt": Data("a".utf8)])
      let outside = try root(["x.sql": Data("old".utf8)]) + "/x.sql"
      let store = ClairWorkbenchStore(persistAt: nil)
      _ = try store.run("project.open", ["path": .string(path)]).get()
      _ = try store.run("file.open", ["path": .string(outside)]).get()
      let tab = try XCTUnwrap(store.state.active)
      guard case .ready = store.buffers.load(tab, root: path) else { return XCTFail("load") }
      try Data("new".utf8).write(to: URL(fileURLWithPath: outside))
      _ = try store.run("file.open", ["path": .string(outside)]).get()
      guard case .ready(let fresh) = store.buffers.load(tab, root: path) else { return XCTFail("reload") }
      XCTAssertEqual(fresh.buffer.snapshot.string(), "new")

      store.edited(tab)  // unsaved edits are never replaced by the disk
      try Data("newer".utf8).write(to: URL(fileURLWithPath: outside))
      _ = try store.run("file.open", ["path": .string(outside)]).get()
      guard case .ready(let kept) = store.buffers.load(tab, root: path) else { return XCTFail("kept") }
      XCTAssertEqual(kept.buffer.snapshot.string(), "new")
    }

    func testHomeRowThatOpensAPaneClosesTheEmptyEditor() throws {
      let path = try root(["a.txt": Data("a".utf8)])
      let store = ClairWorkbenchStore(persistAt: nil)
      store.state.choices["projectLayout"] = "空"
      _ = try store.run("project.open", ["path": .string(path)]).get()
      XCTAssertNil(store.state.active)
      store.performFromUI("sidebar.toggle")  // opens no pane: the empty editor stays
      XCTAssertEqual(store.state.tree.leaves.map(\.kind), [.editor])
      store.performFromUI("terminal.show")
      XCTAssertEqual(store.state.tree.leaves.map(\.kind), [.terminal])
      XCTAssertEqual(store.state.tree.focused, store.state.tree.leaves.first?.id)
    }

    func testEditSaveAndDiskDrop() throws {
      let r = try root(["a.txt": Data("hi".utf8)])
      let b = EditorBuffers()
      guard case .ready(let m) = b.load("a.txt", root: r) else { return XCTFail("load") }
      _ = try m.apply([TextEdit(range: TextUTF8Range(UTF8Offset(2), UTF8Offset(2)), replacement: "!")])
      try b.save("a.txt", root: r)
      XCTAssertEqual(try String(contentsOfFile: r + "/a.txt", encoding: .utf8), "hi!")
      b.drop(["a.txt"])
      XCTAssertEqual(b.revision("a.txt"), 1)
      XCTAssertFalse(b.isOpen("a.txt"))
    }

    func testBlamePublishesWholeFileAndDropsWithBuffer() async throws {
      let r = try root(["a.txt": Data("first\nsecond\n".utf8)])
      defer { try? FileManager.default.removeItem(atPath: r) }
      func git(_ arguments: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.currentDirectoryURL = URL(fileURLWithPath: r)
        p.arguments = arguments
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0, "git \(arguments)")
      }
      try git(["init", "-q"])
      try git(["add", "a.txt"])
      try git(["-c", "user.name=Blame Tester", "-c", "user.email=blame@example.invalid", "commit", "-qm", "initial lines"])

      let buffers = EditorBuffers()
      guard case .ready(let manager) = buffers.load("a.txt", root: r) else { return XCTFail("load") }
      buffers.startBlame("a.txt", root: r, snapshot: manager.buffer.snapshot)
      XCTAssertNil(buffers.blame["a.txt"], "no partial annotation while Git is working")
      let loaded = await waitUntil { buffers.blame["a.txt"] != nil }
      XCTAssertTrue(loaded)
      XCTAssertEqual(buffers.blame["a.txt"]?.count, 2) // Git has no entry for the empty line after the final newline.
      XCTAssertEqual(buffers.blame["a.txt"]?.first?.author, "Blame Tester")
      XCTAssertEqual(buffers.blame["a.txt"]?.first?.summary, "initial lines")
      buffers.drop(["a.txt"])
      XCTAssertNil(buffers.blame["a.txt"])
    }

    func testBinaryAndMissingFilesAreRefused() throws {
      let r = try root(["b.bin": Data([0xff, 0xfe, 0x00])])
      let b = EditorBuffers()
      for p in ["b.bin", "nope"] { if case .ready = b.load(p, root: r) { XCTFail(p) } }
    }

    func testImagesOpenAsImagesAndSVGStaysText() throws {
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 3, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
      let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
      let r = try root(["a.png": png, "a.svg": Data("<svg xmlns=\"http://www.w3.org/2000/svg\"/>".utf8)])
      let b = EditorBuffers()
      guard case .image(let image) = b.load("a.png", root: r) else { return XCTFail("png") }
      XCTAssertEqual(image.representations.first?.pixelsWide, 3)
      XCTAssertFalse(b.isOpen("a.png"), "an image is never saved back as text")
      guard case .ready = b.load("a.svg", root: r) else { return XCTFail("svg") }
    }

    func testTenMiBPrefetchAndRapidSwitchingDoNotBlockTheMainActor() async throws {
      let exact = Data(repeating: Character("a").asciiValue!, count: EditorBuffers.maxBytes)
      let r = try root(["a.swift": exact, "b.swift": exact])
      defer { try? FileManager.default.removeItem(atPath: r) }
      let buffers = EditorBuffers()
      var tasks: [Task<Void, Never>] = []

      let interactionStart = ProcessInfo.processInfo.systemUptime
      for path in ["a.swift", "b.swift", "a.swift", "b.swift"] {
        tasks.last?.cancel()
        tasks.append(Task { await buffers.prefetch(path, root: r) })
        await Task.yield()
      }
      let interactionElapsed = ProcessInfo.processInfo.systemUptime - interactionStart
      XCTAssertLessThan(interactionElapsed, 0.2, "rapid tab selection must only schedule background work")

      for task in tasks { await task.value }
      XCTAssertTrue(buffers.isOpen("b.swift"), "the final selection must recover even if an earlier load of the same path was cancelled")

      try Data(repeating: Character("b").asciiValue!, count: EditorBuffers.maxBytes + 1)
        .write(to: URL(fileURLWithPath: r + "/too-large.swift"))
      await buffers.prefetch("too-large.swift", root: r)
      guard case .failed(let message)? = buffers.peek("too-large.swift") else { return XCTFail("size limit") }
      XCTAssertTrue(message.contains("\(EditorBuffers.maxBytes >> 20) MiB"))
    }

    func testDropDuringPrefetchRejectsTheOldSnapshot() async throws {
      let old = Data(repeating: Character("x").asciiValue!, count: 5 * 1024 * 1024)
      let r = try root(["a.swift": old])
      defer { try? FileManager.default.removeItem(atPath: r) }
      let buffers = EditorBuffers()
      let task = Task { await buffers.prefetch("a.swift", root: r) }
      await Task.yield()
      try Data("new\n".utf8).write(to: URL(fileURLWithPath: r + "/a.swift"), options: .atomic)
      buffers.drop(["a.swift"])
      await task.value

      guard case .ready(let manager)? = buffers.peek("a.swift") else { return XCTFail("reload") }
      XCTAssertEqual(manager.buffer.snapshot.string(), "new\n")
    }

    func testWorkspacePersistenceRunsOutsideTheMainActor() async throws {
      let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      let file = directory.appending(path: "workspace.json")
      defer { try? FileManager.default.removeItem(at: directory) }

      let store = ClairWorkbenchStore(persistAt: file)
      store.run("palette.commands")
      try await Task.sleep(for: .milliseconds(250))

      XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
      XCTAssertNotNil(WorkbenchState.restore(from: file, scanFiles: false))
    }

    func testBackgroundGitStageKeepsUnsavedEditorBuffer() async throws {
      let r = try root(["a.txt": Data("a".utf8)])
      defer { try? FileManager.default.removeItem(atPath: r) }
      XCTAssertTrue(WorkbenchGit.run(r, ["init", "-b", "main"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "add", "."], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-m", "init"], merge: true).ok)
      try "disk".write(toFile: r + "/a.txt", atomically: true, encoding: .utf8)

      let store = ClairWorkbenchStore(persistAt: nil)
      store.state = WorkbenchState()
      store.state.openProject(WorkbenchProject(name: "git-fixture", path: r))
      store.state.openTab("a.txt")
      guard case .ready(let manager) = store.buffers.load("a.txt", root: r) else { return XCTFail("load") }
      _ = try manager.apply([TextEdit(range: TextUTF8Range(UTF8Offset(4), UTF8Offset(4)), replacement: "-unsaved")])
      store.edited("a.txt")

      let error = await store.performGitFromUI([("git.stage", ["path": .string("a.txt")])])
      XCTAssertNil(error)
      XCTAssertTrue(store.buffers.isOpen("a.txt"))
      XCTAssertEqual(manager.buffer.snapshot.string(), "disk-unsaved")
      XCTAssertTrue(store.state.dirty.contains("a.txt"))
    }

    func testEditMadeDuringSlowBranchSwitchIsPreserved() async throws {
      let r = try root(["a.txt": Data("main".utf8)])
      defer { try? FileManager.default.removeItem(atPath: r) }
      XCTAssertTrue(WorkbenchGit.run(r, ["init", "-b", "main"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "add", "."], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-m", "main"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["switch", "-c", "topic"], merge: true).ok)
      try "topic".write(toFile: r + "/a.txt", atomically: true, encoding: .utf8)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-am", "topic"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["switch", "main"], merge: true).ok)
      let hook = r + "/.git/hooks/post-checkout"
      try "#!/bin/sh\nsleep 0.25\n".write(toFile: hook, atomically: true, encoding: .utf8)
      try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook)

      let store = ClairWorkbenchStore(persistAt: nil)
      try await openWatchedProject(r, in: store)
      store.state.openTab("a.txt")
      guard case .ready(let manager) = store.buffers.load("a.txt", root: r) else { return XCTFail("load") }

      let switching = Task { await store.performGitFromUI([("git.switch", ["name": .string("topic")])]) }
      try await Task.sleep(for: .milliseconds(50))
      _ = try manager.apply([TextEdit(range: TextUTF8Range(UTF8Offset(4), UTF8Offset(4)), replacement: "-unsaved")])
      store.edited("a.txt")

      let switchError = await switching.value
      XCTAssertNil(switchError)
      XCTAssertEqual(WorkbenchGit.currentBranch(r), "topic")
      XCTAssertTrue(store.buffers.isOpen("a.txt"))
      XCTAssertEqual(manager.buffer.snapshot.string(), "main-unsaved")
      XCTAssertTrue(store.state.dirty.contains("a.txt"))
      XCTAssertEqual(try String(contentsOfFile: r + "/a.txt", encoding: .utf8), "topic")
    }

    func testBranchSwitchInvalidatesClosedTabCache() async throws {
      let r = try root(["a.txt": Data("main".utf8)])
      defer { try? FileManager.default.removeItem(atPath: r) }
      XCTAssertTrue(WorkbenchGit.run(r, ["init", "-b", "main"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "add", "."], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-m", "main"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["switch", "-c", "topic"], merge: true).ok)
      try "topic".write(toFile: r + "/a.txt", atomically: true, encoding: .utf8)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-am", "topic"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["switch", "main"], merge: true).ok)

      let store = ClairWorkbenchStore(persistAt: nil)
      try await openWatchedProject(r, in: store)
      store.state.openTab("a.txt")
      guard case .ready(let original) = store.buffers.load("a.txt", root: r) else { return XCTFail("load") }
      XCTAssertEqual(original.buffer.snapshot.string(), "main")
      _ = try store.run("tab.close", ["path": .string("a.txt")]).get()
      XCTAssertTrue(store.buffers.isOpen("a.txt"))

      let switchError = await store.performGitFromUI([("git.switch", ["name": .string("topic")])])
      XCTAssertNil(switchError)
      XCTAssertFalse(store.buffers.isOpen("a.txt"))
      guard case .ready(let reloaded) = store.buffers.load("a.txt", root: r) else { return XCTFail("reload") }
      XCTAssertEqual(reloaded.buffer.snapshot.string(), "topic")
    }

    func testWatcherReplaysExternalEditAfterGitCompletion() async throws {
      let r = try root(["a.txt": Data("main".utf8)])
      defer { try? FileManager.default.removeItem(atPath: r) }
      XCTAssertTrue(WorkbenchGit.run(r, ["init", "-b", "main"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "add", "."], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-m", "main"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["switch", "-c", "topic"], merge: true).ok)

      let store = ClairWorkbenchStore(persistAt: nil)
      try await openWatchedProject(r, in: store)
      let switchError = await store.performGitFromUI([("git.switch", ["name": .string("main")])])
      XCTAssertNil(switchError)
      try "agent".write(toFile: r + "/agent.txt", atomically: true, encoding: .utf8)
      let observed = await waitUntil { store.state.files.contains { $0.path == "agent.txt" } }
      XCTAssertTrue(observed)
    }

    func testEditStartedDuringReplayedScanRemainsDirty() async throws {
      let r = try root(["a.txt": Data("main".utf8)])
      defer { try? FileManager.default.removeItem(atPath: r) }
      XCTAssertTrue(WorkbenchGit.run(r, ["init", "-b", "main"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "add", "."], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-m", "main"], merge: true).ok)
      XCTAssertTrue(WorkbenchGit.run(r, ["switch", "-c", "topic"], merge: true).ok)

      let scanner = BlockingFileScanner()
      let store = ClairWorkbenchStore(persistAt: nil, scanFiles: scanner.scan)
      try await openWatchedProject(r, in: store)
      let switchError = await store.performGitFromUI([("git.switch", ["name": .string("main")])])
      XCTAssertNil(switchError)

      scanner.arm()
      try "disk-after".write(toFile: r + "/a.txt", atomically: true, encoding: .utf8)
      try "agent".write(toFile: r + "/agent.txt", atomically: true, encoding: .utf8)
      let replayStarted = await Task.detached { scanner.waitUntilStarted() }.value
      XCTAssertTrue(replayStarted)
      guard case .ready(let manager) = store.buffers.load("a.txt", root: r) else {
        scanner.release.signal()
        return XCTFail("load")
      }
      _ = try manager.apply([
        TextEdit(range: TextUTF8Range(UTF8Offset(10), UTF8Offset(10)), replacement: "-unsaved")
      ])
      store.edited("a.txt")
      scanner.release.signal()

      let applied = await waitUntil { store.state.files.contains { $0.path == "agent.txt" } }
      XCTAssertTrue(applied)
      XCTAssertTrue(store.state.dirty.contains("a.txt"))
      XCTAssertTrue(store.buffers.isOpen("a.txt"))
      XCTAssertEqual(manager.buffer.snapshot.string(), "disk-after-unsaved")
    }
  }
#endif
