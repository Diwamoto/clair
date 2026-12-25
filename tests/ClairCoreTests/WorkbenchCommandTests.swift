import XCTest

@testable import ClairWorkspace

/// V01 test matrix (docs/plans/clair-v01-command-registry.md).
final class WorkbenchCommandTests: XCTestCase {
  let r = CommandRegistry.workbench

  /// `autoEqualize` reacts to every pane count change, not just ⌘D: terminal.show opening a terminal goes through it too.
  func testAutoEqualizeAppliesToTerminalShow() throws {
    var s = WorkbenchState()
    s.toggles["autoEqualize"] = true
    s.tree = PaneTree(single: .editor)
    _ = try r.execute("pane.splitRight", state: &s).get()
    _ = try r.execute("terminal.show", state: &s).get()
    var equalized = s.tree
    equalized.equalize()
    XCTAssertEqual(s.tree, equalized)
    XCTAssertEqual(s.tree.leaves.count, 3)
  }

  /// The activity bar's panels and the HTML preview reload are commands (palette, keys, CLI).
  func testScreenPanelAndPreviewReloadAreCommands() throws {
    var s = WorkbenchState()
    for (id, name) in [("explorer.show", "explorer"), ("tool.showPanel", "tools"),
                       ("git.showChanges", "changes"), ("history.showPanel", "chats")] {
      XCTAssertFalse(try XCTUnwrap(r.commands.first { $0.id == id }).aiAvailable, id)
      _ = try r.execute(id, state: &s).get()
      _ = try r.execute(id, state: &s).get()
      XCTAssertEqual(s.shellRequests[name], 2, id)
    }

    s.tree = PaneTree(single: .editor)
    XCTAssertThrowsError(try r.execute("preview.reload", state: &s).get(), "an editor is not an HTML preview")
    let preview = s.tree.split(s.tree.focused, .horizontal, kind: .preview)
    s.previews[preview] = "page.html"
    s.tree.focus(preview)
    _ = try r.execute("preview.reload", state: &s).get()
    XCTAssertEqual(s.previewReloads, [preview: 1])
    s.previews[preview] = "notes.md"
    XCTAssertThrowsError(try r.execute("preview.reload", state: &s).get(), "a Markdown preview does not reload")
  }

  func testPaletteCommandsUseEnglishNameWithTitleLabel() {
    let s = WorkbenchState()
    let en = r.paletteItems(.commands, query: "split right", state: s).first { $0.id == "pane.splitRight" }
    XCTAssertEqual(en?.title, "Pane: Split Right")
    XCTAssertEqual(en?.detail, "Split Pane Right")
    XCTAssertTrue(r.paletteItems(.commands, query: "split pane right", state: s).contains { $0.id == "pane.splitRight" })
  }

  func testRestartChoicesAreSeparatePaletteCommands() throws {
    var state = WorkbenchState()
    state.palette = .commands
    XCTAssertEqual(r.paletteItems(.commands, query: "restart", state: state).map(\.id).filter { $0 == "window.restart" || $0 == "app.restart" }, ["window.restart", "app.restart"])
    XCTAssertEqual(try r.execute("window.restart", state: &state).get(), .ok)
    XCTAssertNil(state.palette)
    XCTAssertEqual(r.execute("app.restart", state: &state), .failure(CommandError(.confirmationRequired, "app.restart is external")))
  }

  func testPaletteAndHarnessProduceSameTransitionAndResult() {
    var viaPalette = WorkbenchState(), viaHarness = WorkbenchState()
    for (query, id) in [("split right", "pane.splitRight"), ("split down", "pane.splitDown"), ("equalize", "pane.equalize"), ("close pane", "pane.close")] {
      let item = r.paletteItems(.commands, query: query, state: viaPalette).first { $0.id == id }!
      let a = r.execute(item.id, item.input, state: &viaPalette)
      let b = r.execute(id, state: &viaHarness)
      XCTAssertEqual(a, b, id)
      XCTAssertEqual(viaPalette, viaHarness, id)
    }
    let file = r.paletteItems(.files, query: "pane-layout", state: viaPalette)[0]
    r.execute(file.id, file.input, state: &viaPalette)
    r.execute("tab.open", ["path": .string("docs/architecture/pane-layout.md")], state: &viaHarness)
    XCTAssertEqual(viaPalette, viaHarness)
    XCTAssertEqual(r.execute("state.snapshot", state: &viaHarness), .success(.snapshot(viaPalette)))
  }

  func testCompareWithDiffsActiveFileAgainstPickedFile() throws {
    var s = WorkbenchState()
    s.projects = [WorkbenchProject(name: "Sample", path: "/tmp")]
    s.project = "Sample"
    let cmd = r.paletteItems(.commands, query: "compare with", state: s)[0]
    XCTAssertEqual(cmd.id, "palette.compare")
    s.active = nil
    if case .success = r.preflight(cmd.id, [:], s) { XCTFail("needs an active file") }
    r.execute("tab.open", ["path": .string("docs/architecture/pane-layout.md")], state: &s)
    XCTAssertEqual(try r.execute(cmd.id, state: &s).get(), .ok)
    XCTAssertEqual(s.palette, .compare)
    let rows = r.paletteItems(.compare, query: "", state: s)
    XCTAssertFalse(rows.map(\.title).contains("docs/architecture/pane-layout.md"))
    let pick = rows[0]
    _ = try r.execute(pick.id, pick.input, state: &s).get()
    XCTAssertEqual(s.activeDiff?.path, "docs/architecture/pane-layout.md")
    XCTAssertEqual(s.activeDiff?.against, pick.title)
  }

  func testCompareWithListsRecentlyOpenedFilesFirstAndPersistsThem() throws {
    var s = WorkbenchState()
    s.projects = [WorkbenchProject(name: "Sample", path: "/tmp")]
    s.project = "Sample"
    let paths = s.files.filter { $0.status != "D" }.map(\.path).suffix(3)
    for p in paths { r.execute("tab.open", ["path": .string(p)], state: &s) }
    let rows = r.paletteItems(.compare, query: "", state: s).map(\.title)
    XCTAssertEqual(Array(rows.prefix(2)), paths.dropLast().reversed())
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
    try s.save(to: url)
    XCTAssertEqual(WorkbenchState.restore(from: url, scanFiles: false)?.recent, s.recent)
    // Open Recent reopens the same list.
    XCTAssertEqual(try r.execute("palette.recent", state: &s).get(), .ok)
    let recent = r.paletteItems(.recent, query: "", state: s)
    XCTAssertEqual(recent.map(\.title), paths.dropLast().reversed())
    _ = try r.execute(recent[1].id, recent[1].input, state: &s).get()
    XCTAssertEqual(s.active, paths.first.map { "/tmp/" + $0 })
  }

  // Every setting is reachable from ⌘K without opening the settings window.
  func testPaletteChangesSettingsAndInstallsTheCLI() {
    var s = WorkbenchState()
    let wrap = r.paletteItems(.commands, query: "turn word wrap on", state: s)[0]
    XCTAssertEqual(r.execute(wrap.id, wrap.input, state: &s), .success(.ok))
    XCTAssertEqual(s.toggles["softWrap"], true)
    XCTAssertEqual(r.paletteItems(.commands, query: "settings: turn word wrap", state: s).map(\.title), ["Settings: turn Word wrap off"])
    let tab = r.paletteItems(.commands, query: "tab width to 4", state: s)[0]
    r.execute(tab.id, tab.input, state: &s)
    XCTAssertEqual(s.choices["tabWidth"], "4")
    XCTAssertTrue(r.paletteItems(.commands, query: "clair command", state: s).contains { $0.id == "cli.install" })
    XCTAssertEqual(WorkbenchState.settingTitles.keys.sorted(), (WorkbenchState.toggleKeys + WorkbenchState.choiceOptions.keys).sorted())
  }

  func testUnusedAgentLeavesLaunchItems() {
    var s = WorkbenchState()
    XCTAssertEqual(s.usedAgents, AgentProfile.all)
    r.execute("settings.set", ["key": .string(WorkbenchState.agentKey("codex")), "value": .bool(false)], state: &s)
    XCTAssertFalse(s.usedAgents.contains { $0.id == "codex" })
    let launches = r.paletteItems(.commands, query: "", state: s).filter { $0.id == "agent.launch" }.map { $0.input["profile"]?.string }
    XCTAssertFalse(launches.contains("codex"))
    XCTAssertTrue(launches.contains("claude"))
  }

  func testChooseProjectHasCmdShiftNAndIsHiddenFromAgents() throws {
    let d = try XCTUnwrap(r.commands.first { $0.id == "project.choose" })
    XCTAssertEqual(d.shortcut, "⌘⇧N")
    XCTAssertFalse(d.aiAvailable)  // opening a folder widens what is readable; the picker is the user's
    XCTAssertEqual(r.commands.filter { $0.shortcut == "⌘⇧N" }.count, 1)
  }

  func testNewFileHasCmdNAndNeedsAProject() throws {
    let d = try XCTUnwrap(r.commands.first { $0.id == "file.new" })
    XCTAssertEqual(d.shortcut, "⌘N")
    XCTAssertFalse(d.aiAvailable)
    XCTAssertEqual(r.commands.filter { $0.shortcut == "⌘N" }.count, 1)
    var s = WorkbenchState()
    XCTAssertEqual(r.execute("file.new", [:], state: &s).failure?.code, .preconditionFailed)
    s.openProject(WorkbenchProject(name: "p", path: "/tmp/p"), scanFiles: false)
    XCTAssertNil(r.execute("file.new", [:], state: &s).failure)
  }

  func testNewFileOpensAnUnsavedUntitledTabBesideTheActiveFileAndFocusesTheEditor() throws {
    var s = WorkbenchState()
    s.openProject(WorkbenchProject(name: "p", path: "/tmp/p"), scanFiles: false)
    s.tree = PaneTree()  // editor | terminals
    s.untitled = []  // openProject opened one
    s.files = [WorkbenchFile(path: "src/a.swift", status: nil), WorkbenchFile(path: "src/Untitled-1", status: nil)]
    s.tabs = ["/tmp/p/src/a.swift"]; s.active = "/tmp/p/src/a.swift"
    _ = try r.execute("pane.focus", ["id": .int(2)], state: &s).get()
    _ = try r.execute("file.new", state: &s).get()
    XCTAssertEqual(s.active, "/tmp/p/src/Untitled-2")  // Untitled-1 is taken on disk
    XCTAssertEqual(s.untitled, ["/tmp/p/src/Untitled-2"])
    XCTAssertEqual(s.tree.focused, s.tree.stack(of: 1)?.last, "its own editor, stacked onto a.swift's")
    XCTAssertEqual(s.selectedTitlebarTab, .file("/tmp/p/src/Untitled-2"))
    _ = try r.execute("file.new", state: &s).get()
    XCTAssertEqual(s.active, "/tmp/p/src/Untitled-3")
    s.refreshStatus(reconcileOpenFiles: true)  // /tmp/p has no files: a.swift's tab goes, the unsaved ones stay
    XCTAssertEqual(s.tabs, ["/tmp/p/src/Untitled-2", "/tmp/p/src/Untitled-3"])
  }

  func testProjectSearchIsACommandWithTheAdvertisedShortcut() throws {
    var state = WorkbenchState()
    XCTAssertEqual(r.commands.first { $0.id == "palette.search" }?.shortcut, "⌘⇧F")
    _ = try r.execute("palette.search", state: &state).get()
    XCTAssertEqual(state.palette, .search)
    _ = try r.execute("palette.close", state: &state).get()
    XCTAssertNil(state.palette)
  }

  func testFindBelongsToTheFocusedEditorOrTerminalElseSearchesTheProject() throws {
    var state = WorkbenchState()
    XCTAssertEqual(r.commands.first { $0.id == "palette.find" }?.shortcut, "⌘F")
    XCTAssertEqual(r.commands.first { $0.id == "editor.replace" }?.shortcut, "⌥⌘F")
    XCTAssertEqual(r.commands.first { $0.id == "editor.fileSymbols" }?.shortcut, "⌘⇧O")
    // A focused editor with a file: the GUI opens its find bar, no palette.
    XCTAssertTrue(state.findTargetsFocusedPane)
    _ = try r.execute("palette.find", state: &state).get()
    XCTAssertNil(state.palette)
    // A focused terminal: same.
    let editor = state.tree.focused
    state.tree.focus(state.tree.split(editor, .horizontal, kind: .terminal))
    XCTAssertEqual(state.tree.leaves.first { $0.id == state.tree.focused }?.kind, .terminal)
    _ = try r.execute("palette.find", state: &state).get()
    XCTAssertNil(state.palette)
    // An HTML, Markdown or CSV / TSV preview searches itself; a preview of anything else falls back.
    state.tree.focus(state.tree.split(state.tree.focused, .horizontal, kind: .preview))
    _ = try r.execute("palette.find", state: &state).get()
    XCTAssertEqual(state.palette, .search)
    for file in ["page.html", "notes.md", "data.csv", "data.tsv"] {
      state.palette = nil
      state.previews[state.tree.focused] = file
      _ = try r.execute("palette.find", state: &state).get()
      XCTAssertNil(state.palette, file)
    }
    // No file in the editor: falls back to the Project search.
    var empty = WorkbenchState()
    empty.active = nil
    _ = try r.execute("palette.find", state: &empty).get()
    XCTAssertEqual(empty.palette, .search)
  }

  func testZoomStepsOnlyTheFocusedPaneAndReloadIsCommandR() throws {
    var state = WorkbenchState()
    state.tree = PaneTree()  // editor 1 | terminals 2, 3
    XCTAssertEqual(r.commands.first { $0.id == "window.restart" }?.shortcut, "⌘R")
    _ = try r.execute("editor.zoomIn", state: &state).get()
    XCTAssertEqual(state.fontSize(pane: 1, .editor), 13)
    XCTAssertEqual(state.fontSize(pane: 2, .terminal), 13)  // other panes and the settings stay
    XCTAssertEqual(state.choices["editorFontSize"], "12")
    state.tree.focus(2)
    for _ in 0..<200 { _ = try r.execute("editor.zoomInAlt", state: &state).get() }
    XCTAssertEqual(state.fontSize(pane: 2, .terminal), 100)
    for _ in 0..<300 { _ = try r.execute("editor.zoomOut", state: &state).get() }
    XCTAssertEqual(state.fontSize(pane: 2, .terminal), 1)
    XCTAssertEqual(state.fontSize(pane: 3, .terminal), 13)
    _ = try r.execute("editor.zoomReset", state: &state).get()
    XCTAssertNil(state.fontZoom[2])
    XCTAssertEqual(state.fontZoom, [1: 1])
    // A pane's steps sit on the setting: a new base moves the zoomed pane with it.
    _ = try r.execute("settings.choose", ["key": .string("editorFontSize"), "value": .string("20")], state: &state).get()
    XCTAssertEqual(state.fontSize(pane: 1, .editor), 21)
    // Saved with the Project's layout.
    let layout = try JSONDecoder().decode(ProjectLayout.self, from: JSONEncoder().encode(state.layout))
    XCTAssertEqual(layout.fontZoom, [1: 1])
    XCTAssertEqual(WorkbenchState.canonicalShortcut("⌘+"), "⌘+")
  }

  func testFontSizeSettingTakesAnyNumberInRange() {
    var s = WorkbenchState()
    for v in ["15", "12.5", "1", "100"] {
      XCTAssertEqual(r.execute("settings.choose", ["key": .string("terminalFontSize"), "value": .string(v)], state: &s), .success(.ok))
      XCTAssertEqual(s.choices["terminalFontSize"], v)
    }
    for v in ["0", "101", "abc", "", "nan", "inf"] {
      guard case .failure = r.execute("settings.choose", ["key": .string("editorFontSize"), "value": .string(v)], state: &s) else {
        return XCTFail("\(v) is out of range")
      }
    }
    XCTAssertEqual(s.choices["editorFontSize"], "12")
  }

  func testTabShortcutsCycleFilesAndTerminalsInTitlebarOrder() throws {
    var state = WorkbenchState()
    state.tree = PaneTree()  // editor | agent / terminal: the layout these tests place into, not the single-editor default
    state.tabs = ["first.swift", "second.swift"]
    state.active = "first.swift"
    XCTAssertEqual(state.titlebarTabs, [.file("first.swift"), .file("second.swift"), .terminal(2), .terminal(3)])
    XCTAssertEqual(state.selectedTitlebarTab, .file("first.swift"))
    XCTAssertEqual(r.commands.first { $0.id == "tab.next" }?.shortcut, "⌃⌘→")
    XCTAssertEqual(r.commands.first { $0.id == "tab.previous" }?.shortcut, "⌃⌘←")
    _ = try r.execute("tab.next", state: &state).get()
    XCTAssertEqual(state.active, "second.swift")
    let second = try XCTUnwrap(state.editorPane(showing: "second.swift"))  // its own editor, opened on the way
    XCTAssertEqual(state.tree.focused, second)
    XCTAssertEqual(state.selectedTitlebarTab, .file("second.swift"))
    _ = try r.execute("tab.next", state: &state).get()
    XCTAssertEqual(state.tree.focused, 2)
    XCTAssertEqual(state.selectedTitlebarTab, .terminal(2))
    _ = try r.execute("pane.focus", ["id": .int(1)], state: &state).get()
    XCTAssertEqual(state.selectedTitlebarTab, .file("first.swift"))
    _ = try r.execute("pane.focus", ["id": .int(2)], state: &state).get()
    XCTAssertEqual(state.selectedTitlebarTab, .terminal(2))
    _ = try r.execute("tab.activate", ["path": .string("first.swift")], state: &state).get()
    XCTAssertEqual(state.tree.focused, 1)
    XCTAssertEqual(state.selectedTitlebarTab, .file("first.swift"))
    _ = try r.execute("tab.next", state: &state).get()
    _ = try r.execute("tab.next", state: &state).get()
    XCTAssertEqual(state.tree.focused, 2)
    _ = try r.execute("tab.previous", state: &state).get()
    XCTAssertEqual(state.active, "second.swift")
    XCTAssertEqual(state.tree.focused, second)
    _ = try r.execute("tab.previous", state: &state).get()
    XCTAssertEqual(state.active, "first.swift")
    XCTAssertEqual(state.tree.focused, 1)
    _ = try r.execute("tab.previous", state: &state).get()
    XCTAssertEqual(state.tree.focused, 3)
    _ = try r.execute("tab.next", state: &state).get()
    XCTAssertEqual(state.tree.focused, 1)
  }

  func testTabCycleCrossesProjectGroups() throws {
    var state = WorkbenchState()
    state.projects = [WorkbenchProject(name: "A", path: "/a"), WorkbenchProject(name: "B", path: "/b")]
    state.project = "A"
    state.tabs = ["a.swift"]
    state.active = "a.swift"
    var b = ProjectLayout()
    b.tabs = ["b1.swift", "b2.swift"]
    b.active = "b2.swift"
    b.tree.split(1, .horizontal, kind: .editor)
    b.editorFiles = [1: "b1.swift"]
    state.layouts["B"] = b
    _ = try r.execute("tab.next", state: &state).get()
    XCTAssertEqual(state.project, "B")
    XCTAssertEqual(state.active, "b1.swift")
    _ = try r.execute("tab.previous", state: &state).get()
    XCTAssertEqual(state.project, "A")
    _ = try r.execute("tab.previous", state: &state).get()
    XCTAssertEqual(state.project, "B")
    XCTAssertEqual(state.active, "b2.swift")
  }

  func testTabCycleSkipsFoldedGroups() throws {
    var state = WorkbenchState()
    state.projects = ["A", "B", "C"].map { WorkbenchProject(name: $0, path: "/" + $0) }
    state.project = "A"
    state.tabs = ["a.swift"]
    state.active = "a.swift"
    for name in ["B", "C"] { var l = ProjectLayout(); l.tabs = [name + ".swift"]; l.active = l.tabs[0]; state.layouts[name] = l }
    state.collapsedGroups = ["B"]
    _ = try r.execute("tab.next", state: &state).get()
    XCTAssertEqual(state.project, "C")
    _ = try r.execute("tab.previous", state: &state).get()
    XCTAssertEqual(state.project, "A")
  }

  func testDiffIsOrderedSelectableAndClosableLikeOtherTabs() throws {
    var state = WorkbenchState()
    state.projects = [WorkbenchProject(name: "Sample", path: "/tmp")]
    state.project = "Sample"
    state.tabs = ["/tmp/first.swift", "/tmp/second.swift"]
    state.active = "/tmp/first.swift"
    let diff = WorkbenchDiffTab(path: "first.swift", staged: false, untracked: false, root: "/tmp")
    let input: CommandInput = ["path": .string(diff.path), "staged": .bool(false), "untracked": .bool(false)]
    _ = try r.execute("diff.open", input, state: &state).get()
    XCTAssertEqual(state.selectedTitlebarTab, .diff(diff))
    XCTAssertEqual(state.titlebarTabs.filter { $0 == .diff(diff) }.count, 1)
    // It has no pane of its own: it follows its editor's file, and is dragged only among diffs.
    XCTAssertEqual(state.titlebarTabs, [.file("/tmp/first.swift"), .file("/tmp/second.swift"), .diff(diff)])
    let other = WorkbenchDiffTab(path: "second.swift", staged: false, untracked: false, root: "/tmp")
    state.diffTabs.append(other)
    _ = try r.execute("tab.reorder", ["source": .string(WorkbenchTab.diff(diff).dragID), "target": .string(WorkbenchTab.file("/tmp/first.swift").dragID)], state: &state).get()
    XCTAssertEqual(state.diffTabs, [diff, other])
    _ = try r.execute("tab.reorder", ["source": .string(WorkbenchTab.diff(diff).dragID), "target": .string(WorkbenchTab.diff(other).dragID)], state: &state).get()
    XCTAssertEqual(state.titlebarTabs, [.file("/tmp/first.swift"), .file("/tmp/second.swift"), .diff(other), .diff(diff)])
    state.diffTabs = [diff]
    _ = try r.execute("tab.next", state: &state).get()
    XCTAssertEqual(state.selectedTitlebarTab, .file("/tmp/first.swift"))
    _ = try r.execute("diff.activate", input, state: &state).get()
    _ = try r.execute("diff.close", input, state: &state).get()
    XCTAssertNil(state.activeDiff)
    XCTAssertFalse(state.titlebarTabs.contains(.diff(diff)))
    XCTAssertEqual(state.selectedTitlebarTab, .file("/tmp/second.swift"), "the tab before it")
  }

  func testDiffTabsRestoreWithProjectAndOldLayoutStillDecodes() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let snapshot = folder.appending(path: "workspace.json")
    var state = WorkbenchState()
    state.openProject(WorkbenchProject(name: "Sample", path: folder.path), scanFiles: false)
    let diff = WorkbenchDiffTab(path: "changed.swift", staged: false, untracked: false, root: folder.path)
    state.openDiff(diff)
    let preview = state.tree.split(state.tree.focused, .horizontal, kind: .preview)
    state.previews = [preview: folder.path + "/README.md"]
    try state.save(to: snapshot)
    let restored = try XCTUnwrap(WorkbenchState.restore(from: snapshot, scanFiles: false))
    XCTAssertEqual(restored.activeDiff, diff)
    XCTAssertEqual(restored.previews, [preview: folder.path + "/README.md"])
    XCTAssertEqual(restored.titlebarTabs, state.titlebarTabs)

    // Old persisted layouts omit every diff field; decoding must supply empty defaults.
    var oldLayout = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state.layout)) as? [String: Any])
    oldLayout.removeValue(forKey: "diffTabs")
    oldLayout.removeValue(forKey: "activeDiff")
    oldLayout.removeValue(forKey: "previews")
    let decoded = try JSONDecoder().decode(ProjectLayout.self, from: JSONSerialization.data(withJSONObject: oldLayout))
    XCTAssertTrue(decoded.diffTabs.isEmpty)
    XCTAssertTrue(decoded.previews.isEmpty)
  }

  func testDiffSharesTheScreenWithOtherPanes() throws {
    var state = WorkbenchState()
    state.tree = PaneTree()  // editor | agent / terminal: the layout these tests place into, not the single-editor default
    let diff = WorkbenchDiffTab(path: "first.swift", staged: false, untracked: false)
    state.openDiff(diff)
    let editor = try XCTUnwrap(state.diffPane)
    XCTAssertEqual(state.selectedTitlebarTab, .diff(diff))
    // Focusing or closing another pane leaves the diff in its editor.
    _ = try r.execute("pane.focus", ["id": .int(2)], state: &state).get()
    XCTAssertEqual(state.selectedTitlebarTab, .terminal(2))
    XCTAssertEqual(state.activeDiff, diff)
    _ = try r.execute("pane.close", state: &state).get()
    XCTAssertEqual(state.activeDiff, diff)
    _ = try r.execute("pane.focus", ["id": .int(editor)], state: &state).get()
    XCTAssertEqual(state.selectedTitlebarTab, .diff(diff))
    // ⌘W on the editor showing the diff closes the diff tab, not the pane.
    _ = try r.execute("pane.close", state: &state).get()
    XCTAssertNil(state.activeDiff)
    XCTAssertFalse(state.diffTabs.contains(diff))

    // A pinned split editor taking focus becomes the current editor and shows its file; the diff tab stays.
    state.tabs = ["first.swift"]; state.active = "first.swift"
    state.tree.ensureEditorAtLeft()
    let pinned = state.tree.split(state.tree.focused, .horizontal, kind: .editor)
    state.editorFiles = [pinned: "first.swift"]
    state.openDiff(diff)
    XCTAssertNotEqual(state.diffPane, pinned)
    _ = try r.execute("pane.focus", ["id": .int(pinned)], state: &state).get()
    XCTAssertNil(state.activeDiff)
    XCTAssertTrue(state.diffTabs.contains(diff))
  }

  func testRecommendedLayoutIsOnlyTheStartClosingTheLastTabClosesTheEditorSlot() {
    var s = WorkbenchState()
    s.openProject(WorkbenchProject(name: "p", path: "/tmp/p"), scanFiles: false)
    s.tabs = ["a.txt"]; s.active = "a.txt"
    _ = try! r.execute("tab.close", state: &s).get()
    // No New File (it respawned as Untitled-1, -2, … on every close; owner, 2026-12-02) and no home screen.
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.terminal])
    XCTAssertTrue(s.tabs.isEmpty)
    XCTAssertTrue(s.untitled.isEmpty)
  }

  func testOpeningADiffBringsBackAnEditorPane() throws {
    var state = WorkbenchState()
    state.choices["projectLayout"] = "空"
    state.tree = PaneTree(single: .terminal)
    state.tabs = []; state.active = nil
    let diff = WorkbenchDiffTab(path: "first.swift", staged: false, untracked: false)
    state.openDiff(diff)
    XCTAssertEqual(state.tree.leaves.map(\.kind), [.editor, .terminal])
    XCTAssertEqual(state.tree.focused, state.diffPane)
    state.dropEmptyEditors()
    XCTAssertNotNil(state.diffPane, "an editor showing a diff is not empty")
    state.closeDiff(diff)
    XCTAssertEqual(state.tree.leaves.map(\.kind), [.terminal])

    state.panesClosed = true
    state.openDiff(diff)
    XCTAssertFalse(state.panesClosed)
    XCTAssertNotNil(state.diffPane)
  }

  func testUsageSectionIsReachableThroughSettingsCommand() throws {
    var state = WorkbenchState()
    let tabs = state.tabs
    _ = try r.execute("settings.open", ["section": .string("使用状況")], state: &state).get()
    XCTAssertTrue(state.settingsOpen)  // the modal, and no editor tab (2026-12-23 owner)
    XCTAssertEqual(state.section, WorkbenchState.usageSection)
    XCTAssertEqual(state.tabs, tabs)
    XCTAssertFalse(state.keepsTab("usage:", scanned: []), "a saved usage tab closes on restore")
  }

  func testSettingsOpenStartsOnTheSectionList() throws {
    var state = WorkbenchState()
    _ = try r.execute("settings.open", ["section": .string("エディタ")], state: &state).get()
    XCTAssertEqual(state.section, "エディタ")
    _ = try r.execute("settings.open", [:], state: &state).get()
    XCTAssertTrue(state.settingsOpen)
    XCTAssertEqual(state.section, "")
  }

  func testTerminalShortcutOpensOnlyOneAndSplitShortcutsKeepTheirDirections() throws {
    var state = WorkbenchState()
    state.choices["projectLayout"] = "空"
    state.tree = PaneTree(single: .editor)
    state.panesClosed = true

    XCTAssertEqual(r.commands.first { $0.id == "terminal.show" }?.shortcut, "⌘J")
    XCTAssertEqual(r.commands.first { $0.id == "pane.splitRight" }?.shortcut, "⌘D")
    XCTAssertEqual(r.commands.first { $0.id == "pane.splitDown" }?.shortcut, "⌘⇧D")
    XCTAssertNil(r.commands.first { $0.id == "debug.open" }?.shortcut)

    state.active = nil
    _ = try r.execute("terminal.show", state: &state).get()
    XCTAssertFalse(state.panesClosed)
    XCTAssertEqual(state.tree.leaves.map(\.kind), [.terminal], "the terminal replaces the home screen")
    let terminal = state.tree.focused
    _ = try r.execute("tab.open", ["path": .string("docs/architecture/pane-layout.md")], state: &state).get()
    XCTAssertEqual(state.tree.leaves.map(\.kind), [.editor, .terminal])
    state.tree.toggleMaximize()  // the editor
    _ = try r.execute("terminal.show", state: &state).get()
    XCTAssertEqual(state.tree.leaves.map(\.kind), [.editor, .terminal])
    XCTAssertEqual(state.tree.focused, terminal)
    XCTAssertNil(state.tree.maximized)

    _ = try r.execute("pane.splitRight", state: &state).get()
    _ = try r.execute("pane.splitDown", state: &state).get()
    XCTAssertEqual(state.tree.leaves.map(\.kind), [.editor, .terminal, .terminal, .terminal])
    guard case .split(.horizontal, _, _, let right) = state.tree.root,
      case .split(.horizontal, _, _, let lower) = right,
      case .split(.vertical, _, _, .leaf(let focused, .terminal)) = lower
    else { return XCTFail("right and down splits must keep their directions") }
    XCTAssertEqual(state.tree.focused, focused)

    XCTAssertEqual(r.commands.first { $0.id == "pane.splitStacked" }?.shortcut, "⌃⌘D")
    _ = try r.execute("pane.splitStacked", state: &state).get()
    _ = try r.execute("pane.splitStacked", state: &state).get()
    XCTAssertEqual(state.tree.leaves.count, 6)
    XCTAssertEqual(state.tree.stack(of: state.tree.focused), [focused, state.tree.focused - 1, state.tree.focused],
                   "⌃⌘D opens a new pane as a tab of the focused pane's stack")
  }

  func testSchemaValidation() {
    var s = WorkbenchState()
    let bad: [(String, CommandInput)] = [
      ("pane.focus", [:]),  // missing
      ("pane.focus", ["id": .string("1")]),  // wrong type
      ("pane.splitRight", ["x": .int(1)]),  // unknown argument
      ("settings.open", ["section": .string("存在しない")]),  // not allowed
    ]
    for (id, input) in bad {
      XCTAssertEqual(r.execute(id, input, state: &s).failure?.code, .invalidInput, id)
    }
    XCTAssertEqual(r.execute("nope", state: &s).failure?.code, .unknownCommand)
    XCTAssertEqual(r.execute("pane.focus", ["id": .int(99)], state: &s).failure?.code, .preconditionFailed)
    XCTAssertEqual(s, WorkbenchState(), "failed commands must not mutate state")
  }

  func testClosingAnEditorClosesItsTabAndOpeningBringsItBackOnTheLeft() throws {
    var s = WorkbenchState()
    s.tree = PaneTree()  // editor | agent / terminal: the layout these tests place into, not the single-editor default
    let file = try XCTUnwrap(s.active)
    // Like a terminal pane and its tab: the editor goes with its file tab.
    try r.execute("pane.close", state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.terminal, .terminal])
    XCTAssertEqual(s.tabs, [])
    s.openTab(file)
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor, .terminal, .terminal])
    XCTAssertEqual(s.tree.leaves.first?.id, s.tree.focused)
    // Once open, the editor moves and swaps like any pane.
    try r.execute("pane.move", ["id": .int(3), "target": .int(s.tree.focused), "edge": .string("left")], state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.terminal, .editor, .terminal])
    // The only pane closes its file and stays as the home screen.
    var single = WorkbenchState()
    try r.execute("pane.close", state: &single).get()
    XCTAssertEqual(single.tree.leaves.map(\.kind), [.editor])
    XCTAssertNil(single.active)
  }

  func testEachFileHasItsOwnEditorPane() throws {
    var s = WorkbenchState()
    s.tabs = ["a.swift", "b.swift", "c.swift"]; s.active = "a.swift"  // only a.swift has a pane yet
    let left = s.tree.focused
    // Dropping a pane-less tab on the left editor's bottom edge opens it below, focused; the left editor keeps a.swift.
    guard case .pane(let below) = try r.execute("tab.split", ["path": .string("b.swift"), "target": .int(left), "edge": .string("bottom")], state: &s).get()
    else { return XCTFail("no pane") }
    XCTAssertEqual(s.tree.leaves.map(\.id), [left, below])
    XCTAssertEqual(s.tree.focused, below)
    XCTAssertEqual(s.active, "b.swift")
    XCTAssertEqual(s.editorFiles, [left: "a.swift"])
    // A tab with no pane opens its own editor, stacked onto the focused one; the others keep their files.
    try r.execute("tab.activate", ["path": .string("c.swift")], state: &s).get()
    let c = try XCTUnwrap(s.tree.stack(of: below)?.last)
    XCTAssertEqual(s.tree.stack(of: below), [below, c])
    XCTAssertEqual(s.tree.focused, c)
    XCTAssertEqual(s.editorFiles, [left: "a.swift", below: "b.swift"])
    // Focusing another editor makes it current: the tab bar follows it.
    try r.execute("pane.focus", ["id": .int(left)], state: &s).get()
    XCTAssertEqual(s.active, "a.swift")
    XCTAssertEqual(s.editorFiles, [below: "b.swift", c: "c.swift"])
    // A tab click focuses the file's own editor, like a terminal tab.
    try r.execute("tab.activate", ["path": .string("c.swift")], state: &s).get()
    XCTAssertEqual(s.tree.focused, c)
    XCTAssertEqual(s.editorFiles, [left: "a.swift", below: "b.swift"])
    // Dragging its titlebar tab moves that pane (out of its stack here), not a copy.
    try r.execute("tab.split", ["path": .string("c.swift"), "target": .int(left), "edge": .string("right")], state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.id), [left, c, below])
    XCTAssertNil(s.tree.stack(of: below))
    // Dropped on its own pane it stays; ⌘D makes a copy, and closing the copy keeps the tab.
    try r.execute("tab.split", ["path": .string("c.swift"), "target": .int(c), "edge": .string("left")], state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.id), [left, c, below])
    try r.execute("pane.splitRight", state: &s).get()
    XCTAssertEqual(s.editorFiles[c], "c.swift")
    XCTAssertEqual(s.active, "c.swift")
    XCTAssertEqual(s.tree.leaves.count, 4)
    try r.execute("pane.close", state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.id), [left, c, below])
    XCTAssertTrue(s.tabs.contains("c.swift"))
    // Closing the tab closes its editor; the next one shows.
    try r.execute("tab.close", ["path": .string("c.swift")], state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.id), [left, below])
    XCTAssertTrue(s.tree.isValid)
    // A terminal is not a target.
    s.tree.split(left, .horizontal, kind: .terminal)
    let terminal = s.tree.leaves.first { $0.kind == .terminal }!.id
    XCTAssertEqual(r.execute("tab.split", ["path": .string("b.swift"), "target": .int(terminal), "edge": .string("left")], state: &s).failure?.code, .preconditionFailed)
  }

  /// Any open (agents, the CLI, the explorer) stacks a file onto the editor instead of replacing what it shows.
  func testOpenedFilesStackOntoTheEditor() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).standardizedFileURL
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    for f in ["a.swift", "b.swift", "c.swift"] { try Data().write(to: root.appending(path: f)) }
    func open(_ f: String) throws { try r.execute("file.open", ["path": .string(root.appending(path: f).path)], state: &s).get() }
    var s = WorkbenchState()
    s.choices["projectLayout"] = "おすすめ"
    s.openProject(WorkbenchProject(name: "p", path: root.path), scanFiles: false)
    let editor = s.tree.leaves[0].id, terminal = s.tree.focused
    let at = { (f: String) in root.path + "/" + f }
    try open("a.swift")  // the editor shows nothing yet: it just opens there
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor, .terminal])
    try open("b.swift")
    let b = try XCTUnwrap(s.tree.stack(of: editor)?.last)
    XCTAssertEqual(s.tree.stack(of: editor), [editor, b])
    XCTAssertEqual(s.editorFiles, [editor: at("a.swift")])
    XCTAssertEqual(s.active, at("b.swift"))
    XCTAssertEqual(s.tree.focused, terminal, "the agent's terminal keeps focus")
    XCTAssertEqual(s.tree.frame(of: b), .stack(selected: b, panes: [.leaf(id: editor, kind: .editor), .leaf(id: b, kind: .editor)]))
    try open("c.swift")
    XCTAssertEqual(s.tree.stack(of: editor)?.count, 3)
    // A file an editor already shows comes forward there, not in a fourth editor.
    try open("a.swift")
    XCTAssertEqual(s.tree.stack(of: editor)?.count, 3)
    XCTAssertEqual(s.active, at("a.swift"))
    XCTAssertNil(s.editorFiles[editor])
    XCTAssertEqual(Set(s.editorFiles.values), [at("b.swift"), at("c.swift")])
    XCTAssertEqual(s.tree.focused, terminal)
    // Closing a tab closes its stacked editor; opening it again stacks it again.
    try r.execute("tab.close", ["path": .string("b.swift")], state: &s).get()
    XCTAssertEqual(s.tree.stack(of: editor)?.count, 2)
    XCTAssertFalse(s.editorFiles.values.contains(at("b.swift")))
    try open("b.swift")
    XCTAssertEqual(s.tree.stack(of: editor)?.count, 3)
    // A tab whose file is on disk but outside the scan survives the first scan after a restart.
    s.files = []; s.filesCache = [:]
    s.applyDiskChange([], files: [])
    XCTAssertEqual(Set(s.tabs), [at("a.swift"), at("b.swift"), at("c.swift")])
    // A stacked editor dragged to its own frame's edge splits beside its mates.
    let c = try XCTUnwrap(s.editorFiles.first { $0.value == at("c.swift") }?.key)
    try r.execute("pane.move", ["id": .int(c), "target": .int(editor), "edge": .string("bottom")], state: &s).get()
    XCTAssertNil(s.tree.stack(of: c))
    XCTAssertEqual(s.tree.stack(of: editor)?.count, 2)
    XCTAssertEqual(s.tree.leaves.map(\.id).suffix(2), [c, terminal])
    XCTAssertTrue(s.tree.isValid)
  }

  func testNewProjectOpensOnTheChosenLayout() throws {
    var s = WorkbenchState()  // おすすめ by default: editor | terminal, the terminal focused
    s.openProject(WorkbenchProject(name: "a", path: "/tmp/a"), scanFiles: false)
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor, .terminal])
    XCTAssertEqual(s.tree.focused, s.tree.leaves.last?.id)
    try r.execute("pane.focus", ["id": .int(s.tree.leaves[0].id)], state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor, .terminal], "the empty editor stays beside the terminal")
    s.openProject(WorkbenchProject(name: "w", path: "/tmp/w", origin: "/tmp/a"), scanFiles: false)
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor], "a managed worktree keeps closing itself when idle")

    s.choices["projectLayout"] = "空"
    s.openProject(WorkbenchProject(name: "b", path: "/tmp/b"), scanFiles: false)
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor])
  }

  func testClosingEmptyEditorRemovesItOnlyBesideOtherPanes() throws {
    var s = WorkbenchState()
    s.choices["projectLayout"] = "空"
    s.tree = PaneTree()  // editor | terminals
    let file = s.active!
    try r.execute("tab.close", state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.terminal, .terminal], "no home screen beside the terminals")
    XCTAssertTrue(s.tree.isValid, "a restored layout keeps the terminals")
    try r.execute("tab.open", ["path": .string(file)], state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor, .terminal, .terminal])

    s.tree = PaneTree(single: .editor); s.active = nil
    try r.execute("pane.close", state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor], "the only pane is never removed")
  }

  func testHomeScreenShowsOnlyWhenNothingElseIsOnScreen() throws {
    var s = WorkbenchState()
    s.choices["projectLayout"] = "空"
    s.tree = PaneTree()  // editor 1 | terminals, one open file
    try r.execute("pane.splitRight", state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor, .editor, .terminal, .terminal])
    try r.execute("tab.close", state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.terminal, .terminal])
    try r.execute("pane.close", state: &s).get()
    try r.execute("pane.close", state: &s).get()  // the last terminal: the home screen is all that is left
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor])
    XCTAssertTrue(s.tree.isValid)

    // Editors only: one empty editor stays as the home screen.
    var editors = WorkbenchState()
    editors.choices["projectLayout"] = "空"
    try r.execute("pane.splitRight", state: &editors).get()
    try r.execute("tab.close", state: &editors).get()
    XCTAssertEqual(editors.tree.leaves.map(\.kind), [.editor])

    // A preview or graph beside the empty editor also replaces the home screen.
    var preview = WorkbenchState()
    preview.choices["projectLayout"] = "空"
    preview.tree.split(preview.tree.focused, .horizontal, kind: .preview)
    preview.active = nil
    XCTAssertEqual(preview.tree.leaves.map(\.kind), [.preview])
  }

  func testOpeningFileRepairsLegacyTerminalOnlyLayout() {
    var s = WorkbenchState()
    s.tree = PaneTree(single: .terminal)
    s.panesClosed = true
    _ = r.execute("tab.open", ["path": .string("docs/architecture/pane-layout.md")], state: &s)
    XCTAssertFalse(s.panesClosed)
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.editor, .terminal])
    XCTAssertEqual(s.active, "docs/architecture/pane-layout.md")
  }

  func testClosingEditorPreservesDirtyBuffer() {
    var s = WorkbenchState()
    s.tree = PaneTree()  // editor | agent / terminal: the layout these tests place into, not the single-editor default
    XCTAssertEqual(r.preflight("pane.close", [:], s).success, .write)
    s.dirty.insert(s.active!)
    // Closing the editor closes its file, so unsaved edits ask first, like the tab's ×.
    XCTAssertEqual(r.preflight("pane.close", [:], s).success, .destructive)
    XCTAssertEqual(r.preflight("tab.close", [:], s).success, .destructive)
    XCTAssertEqual(r.execute("pane.close", state: &s).failure?.code, .confirmationRequired)
    XCTAssertEqual(s.tree.leaves.count, 3)
    XCTAssertFalse(s.dirty.isEmpty)

    s.tree.focus(2)  // closing a non-editor pane keeps the buffer → stays write
    XCTAssertEqual(r.preflight("pane.close", [:], s).success, .write)
  }

  func testPreflightNeverLowersFixedRisk() {
    var s = WorkbenchState()
    s.dirty.insert(s.active!)
    for d in r.commands {
      if let risk = r.preflight(d.id, [:], s).success { XCTAssertGreaterThanOrEqual(risk, d.risk, d.id) }
    }
  }

  func testTabMove() {
    var s = WorkbenchState()
    s.tabs = ["a", "b", "c"]
    r.execute("tab.move", ["path": .string("a"), "target": .string("c")], state: &s)
    XCTAssertEqual(s.tabs, ["b", "c", "a"])
    r.execute("tab.move", ["path": .string("a"), "target": .string("b")], state: &s)
    XCTAssertEqual(s.tabs, ["a", "b", "c"])
    XCTAssertEqual(r.execute("tab.move", ["path": .string("x"), "target": .string("b")], state: &s).failure?.code, .preconditionFailed)
  }

  func testReopenClosedTabs() throws {
    var s = WorkbenchState()
    s.tree = PaneTree()  // editor | agent / terminal: the layout these tests place into, not the single-editor default
    let file = s.active!
    try r.execute("tab.close", state: &s).get()
    let terminal = s.tree.leaves.first { $0.kind == .terminal }!.id
    s.tree.focus(terminal)
    try r.execute("pane.close", state: &s).get()
    let terminals = s.tree.leaves.filter { $0.kind == .terminal }.count
    try r.execute("tab.reopenClosed", state: &s).get()  // newest first: a fresh terminal
    XCTAssertEqual(s.tree.leaves.filter { $0.kind == .terminal }.count, terminals + 1)
    try r.execute("tab.reopenClosed", state: &s).get()
    XCTAssertEqual(s.active, file)
    XCTAssertEqual(r.execute("tab.reopenClosed", state: &s).failure?.code, .preconditionFailed)
    for _ in 0..<12 { s.recordClosed(.file(file)) }
    XCTAssertEqual(s.closedTabs.count, 10)
  }

  func testReopenClosedPanesRestoreWhatTheyShowed() throws {
    var s = WorkbenchState()
    s.tree = PaneTree()
    let file = s.active!
    s.files = [WorkbenchFile(path: file, status: nil)]
    // A Claude Code terminal that reported its session resumes it; a plain terminal stays a fresh shell.
    let agentPane = s.tree.leaves.first { $0.kind == .terminal }!.id
    var claude = AgentLaunch(profile: "claude", cwd: "/p")
    claude.session = "0b9d3c1e-3f6a-4c2b-9d1e-2a7b8c9d0e1f"
    s.launches[agentPane] = claude
    s.tree.focus(agentPane)
    try r.execute("pane.close", state: &s).get()
    // An HTML preview and a split editor.
    s.tabs.append("index.html"); s.active = "index.html"; s.files.append(WorkbenchFile(path: "index.html", status: nil))
    try r.execute("editor.markdownPreview", state: &s).get()
    let preview = s.tree.leaves.first { $0.kind == .preview && s.previews[$0.id] == "index.html" }!.id
    s.tree.focus(preview)
    try r.execute("pane.close", state: &s).get()
    s.tree.focus(s.tree.leaves.first { $0.kind == .editor }!.id)
    s.splitFocused(.horizontal)
    let split = s.tree.focused
    try r.execute("pane.close", state: &s).get()
    XCTAssertFalse(s.tree.leaves.contains { $0.id == split })
    let editors = s.tree.leaves.filter { $0.kind == .editor }.count
    try r.execute("tab.reopenClosed", state: &s).get()
    XCTAssertEqual(s.tree.leaves.filter { $0.kind == .editor }.count, editors + 1)
    XCTAssertEqual(s.active, "index.html")
    try r.execute("tab.reopenClosed", state: &s).get()
    XCTAssertEqual(s.previews[s.tree.focused], "index.html")
    XCTAssertEqual(s.tree.leaves.first { $0.id == s.tree.focused }?.kind, .preview)
    try r.execute("tab.reopenClosed", state: &s).get()
    XCTAssertEqual(s.launches[s.tree.focused]?.command, "claude --resume 0b9d3c1e-3f6a-4c2b-9d1e-2a7b8c9d0e1f")
    // A chat comes back on its session.
    try r.execute("agent.chat", confirmed: true, state: &s).get()
    let chat = s.chats[s.tree.focused]!
    try r.execute("pane.close", state: &s).get()
    XCTAssertFalse(s.chats.values.contains(chat))
    try r.execute("tab.reopenClosed", state: &s).get()
    XCTAssertEqual(s.chats[s.tree.focused], chat)
    XCTAssertEqual(s.tree.leaves.first { $0.id == s.tree.focused }?.kind, .chat)
  }

  /// Owner, 2026-12-24: the tabs stand in the panes' order, and dragging one moves its pane.
  func testTabsFollowThePanesOnScreen() throws {
    var s = WorkbenchState()
    s.tree = PaneTree()  // editor 1 | terminal 2 / terminal 3
    s.tabs = ["a", "b"]; s.active = "a"
    try r.execute("pane.move", ["id": .int(3), "target": .int(1), "edge": .string("left")], state: &s).get()
    XCTAssertEqual(s.titlebarTabs, [.terminal(3), .file("a"), .file("b"), .terminal(2)])
    try r.execute("tab.reorder", ["source": .string("terminal:2"), "target": .string(WorkbenchTab.file("a").dragID)], state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.id), [3, 2, 1])
    XCTAssertEqual(s.titlebarTabs, [.terminal(3), .terminal(2), .file("a"), .file("b")])
    // No editor open: the files still have their tabs.
    s.tree.close(1)
    XCTAssertEqual(s.titlebarTabs, [.file("a"), .file("b"), .terminal(3), .terminal(2)])
  }

  /// ADR-0045 (owner, 2026-12-24): one conversation per window, beside the panes and not one of them.
  func testTheConversationIsNotAPane() throws {
    var s = WorkbenchState()
    s.tree = PaneTree(); s.tabs = ["a.swift"]; s.active = "a.swift"
    XCTAssertEqual(r.execute("mate.open", ["path": .string("/etc/hosts")], state: &s).failure?.code, .preconditionFailed)
    let tree = s.tree, tabs = s.titlebarTabs
    s.openMate("/t/a.md"); s.openMate("/t/b.md")
    XCTAssertEqual(s.mate, "/t/b.md"); XCTAssertEqual(s.tree, tree); XCTAssertEqual(s.titlebarTabs, tabs)
    XCTAssertTrue(s.mateFocused); XCTAssertNil(s.focusedPane)
    // ⌘W's command never reaches the shell behind it, and there is no pane to maximize.
    s.tree.focus(2)
    XCTAssertEqual(r.execute("pane.close", state: &s).failure?.code, .preconditionFailed)
    XCTAssertEqual(r.execute("pane.maximize", state: &s).failure?.code, .preconditionFailed)
    XCTAssertEqual(s.tree.leaves.count, 3)
    // It stands before the first pane; opening a file leaves it the keyboard, going to a pane takes it.
    try r.execute("pane.focusNext", state: &s).get(); XCTAssertEqual(s.focusedPane, 1)
    try r.execute("pane.focusPrevious", state: &s).get(); XCTAssertTrue(s.mateFocused)
    try r.execute("pane.focusPrevious", state: &s).get(); XCTAssertEqual(s.focusedPane, 3)
    try r.execute("pane.focusNext", state: &s).get(); XCTAssertTrue(s.mateFocused)
    s.openTab("b.swift"); XCTAssertTrue(s.mateFocused)
    try r.execute("pane.focus", ["id": .int(3)], state: &s).get(); XCTAssertEqual(s.focusedPane, 3)
    // ⌘D in it: a shell right of it.
    s.openMate("/t/b.md")
    try r.execute("pane.splitRight", state: &s).get()
    XCTAssertEqual(s.tree.leaves.first?.id, s.focusedPane); XCTAssertEqual(s.tree.leaves.first?.kind, .terminal)
    // A maximized pane covers it.
    try r.execute("pane.maximize", state: &s).get(); XCTAssertFalse(s.showsMate)
    s.openMate("/t/b.md"); XCTAssertNil(s.tree.maximized); XCTAssertTrue(s.showsMate)
    let panes = s.tree
    try r.execute("mate.close", state: &s).get()
    XCTAssertNil(s.mate); XCTAssertEqual(s.tree, panes); XCTAssertEqual(s.focusedPane, panes.focused)
    XCTAssertEqual(r.execute("mate.close", state: &s).failure?.code, .preconditionFailed)
  }

  /// Beside nothing but the home screen it has the whole area; what opens there takes the empty editor's place.
  func testAConversationAloneTakesTheHomeScreensPlace() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let png = dir.appending(path: "i.png").path
    try Data([0x89, 0, 1]).write(to: URL(fileURLWithPath: png))
    var home = WorkbenchState()
    home.tree = PaneTree(single: .editor); home.tabs = []; home.active = nil
    home.tree.sendToBackground(home.tree.split(1, .horizontal, kind: .terminal))
    let background = home.tree.background
    XCTAssertEqual(background.count, 1)
    home.mate = "/t/a.md"
    XCTAssertTrue(home.showsHome && home.mateFocused, "restored: nothing else could have the keyboard")
    var s = home
    try r.execute("mate.preview", ["path": .string(png), "focus": .bool(false)], state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.preview]); XCTAssertTrue(s.mateFocused)
    XCTAssertEqual(s.tree.background, background, "a Mate's own terminal lives on")
    s = home
    try r.execute("terminal.new", state: &s).get()
    XCTAssertEqual(s.tree.leaves.map(\.kind), [.terminal]); XCTAssertEqual(s.focusedPane, s.tree.focused)
  }

  /// A Mate's own open leaves the owner where they are; the owner's switches its preview to the editor and back in place.
  func testAMatesFileOpensBesideWithoutTakingTheKeyboard() {
    var s = WorkbenchState()
    let editor = s.tree.focused
    s.openTab("mine.md")
    s.openMate("/t/a.md")
    let project = s.project
    func shows(_ kind: PaneKind) -> Int { s.tree.leaves.filter { $0.kind == kind }.count }
    _ = CommandRegistry.openMateFile(&s, "/t/a/plan.md", focus: false)
    s.syncEditorFiles()
    XCTAssertTrue(s.mateFocused); XCTAssertEqual(shows(.preview), 1)
    XCTAssertEqual(PaneTree.columns(s.tree.root), 1, "stacked onto the editor")
    XCTAssertEqual(s.previews[s.tree.shown[0]], "/t/a/plan.md", "in front")
    // To write in: an editor tab of the Project shown, whichever Project owns the file. From an editor the file there stays.
    _ = CommandRegistry.openMateFile(&s, "/t/a/q.sql", edit: true, focus: false)
    s.syncEditorFiles()
    XCTAssertTrue(s.mateFocused); XCTAssertEqual(s.active?.hasSuffix("t/a/q.sql"), true)
    s.mateKeyboard = false; s.tree.focus(editor); s.syncEditorFiles()
    let active = s.active
    s.settingsOpen = true; s.tree.toggleMaximize()
    _ = CommandRegistry.openMateFile(&s, "/t/a/r.sql", edit: true, focus: false)
    s.syncEditorFiles()
    XCTAssertEqual(s.focusedPane, editor); XCTAssertEqual(s.tree.maximized, editor); XCTAssertTrue(s.settingsOpen)
    XCTAssertEqual(s.active, active); XCTAssertTrue(s.tabs.contains { $0.hasSuffix("t/a/r.sql") })
    s.tree.toggleMaximize(); s.settingsOpen = false
    // The owner's button on a preview: the editor takes its place; the attachment clicked again goes to that editor.
    _ = CommandRegistry.openMateFile(&s, "/t/a/plan.md", edit: true)
    XCTAssertEqual(shows(.preview), 0); XCTAssertEqual(s.active?.hasSuffix("t/a/plan.md"), true)
    let there = s.tree.focused
    s.openMate("/t/a.md")
    _ = CommandRegistry.openMateFile(&s, "/t/a/plan.md")
    XCTAssertEqual(s.focusedPane, there); XCTAssertEqual(shows(.preview), 0)
    XCTAssertEqual(s.project, project); XCTAssertEqual(s.mate, "/t/a.md")
  }

  /// Owner, 2026-12-24: each conversation brings back what the panes showed when it was left, if that is still open.
  func testEachConversationBringsItsOwnViewBack() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: dir) }
    var s = WorkbenchState()
    for name in ["one", "two"] {
      try FileManager.default.createDirectory(at: dir.appending(path: name), withIntermediateDirectories: true)
      try Data("x".utf8).write(to: dir.appending(path: "\(name)/b.swift"))
      s.openProject(WorkbenchProject(name: name, path: dir.appending(path: name).path), scanFiles: false)
    }
    func open(_ card: String) { s.openMate(card); s.syncEditorFiles() }
    var front: [WorkbenchTab?] { s.tree.shown.map(s.tab(in:)) }
    s.tree = PaneTree(single: .editor)
    open("/t/a.md")
    _ = CommandRegistry.openMateFile(&s, "/t/a/plan.html"); s.syncEditorFiles()
    let plan = try XCTUnwrap(s.selectedTitlebarTab)
    open("/t/c.md")  // passed through: nothing of its own
    open("/t/b.md")
    XCTAssertEqual(front, [plan], "nothing of its own yet: the panes stay")
    let b = dir.path + "/two/b.swift"
    s.openTab(b); s.tree.focus(try XCTUnwrap(s.editorPane(showing: b))); s.syncEditorFiles()
    XCTAssertEqual(front, [.file(b)])
    open("/t/a.md"); XCTAssertEqual(front, [plan]); XCTAssertTrue(s.mateFocused)
    open("/t/b.md"); XCTAssertEqual(front, [.file(b)]); XCTAssertEqual(s.active, b)
    // A click in the conversation opens the card already shown: what the owner went to stays.
    s.selectTab(plan); open("/t/b.md"); XCTAssertEqual(front, [plan])
    s.selectTab(.file(b)); open("/t/c.md"); XCTAssertEqual(front, [.file(b)])

    // A diff beside another editor and a terminal comes back as the diff.
    let before = s, diff = WorkbenchDiffTab(path: "b.swift", staged: false, untracked: false, root: dir.path + "/two"), c = dir.path + "/two/c.swift"
    s.tabs = [b, c]; s.active = c
    s.tree = PaneTree(); s.editorFiles = [s.tree.split(1, .horizontal, kind: .editor): b]
    s.openDiff(diff); s.tree.focus(2)
    let mixed = front
    XCTAssertEqual(mixed, [.diff(diff), .file(b), .terminal(2), .terminal(3)])
    open("/t/d.md"); s.selectTab(.file(c)); XCTAssertEqual(front.first, .file(c))
    open("/t/c.md"); XCTAssertEqual(front, mixed); XCTAssertEqual(s.tree.focused, 2)
    s = before

    // Kept per Project and across a restart; a Project switch moves no panes by itself.
    s.switchProject(to: s.projects[0], scanFiles: false)
    let one = s.tree
    open("/t/a.md"); XCTAssertEqual(s.tree, one)
    s.switchProject(to: s.projects[1], scanFiles: false)
    XCTAssertEqual(front, [.file(b)])
    let file = dir.appending(path: "workspace.json")
    try s.save(to: file)
    s = try XCTUnwrap(WorkbenchState.restore(from: file, scanFiles: false))
    open("/t/a.md"); XCTAssertEqual(front, [plan])
    // Closed since: it stays closed.
    guard case .preview(let pane) = plan else { return XCTFail("a preview") }
    open("/t/b.md"); s.tree.close(pane)
    open("/t/a.md"); XCTAssertEqual(front, [.file(b)])
  }

  /// ⌘⇧T brings the conversation back from any Project, and switching the Project leaves it.
  func testTheConversationStaysAcrossProjectsAndReopens() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: ClairTodo.dir(home: dir), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let card = ClairTodo.dir(home: dir).appending(path: "a.md").standardizedFileURL.path
    try Data("x".utf8).write(to: URL(fileURLWithPath: card))
    var s = WorkbenchState()
    for name in ["one", "two"] {
      try FileManager.default.createDirectory(at: dir.appending(path: name), withIntermediateDirectories: true)
      s.openProject(WorkbenchProject(name: name, path: dir.appending(path: name).path), scanFiles: false)
    }
    s.openMate(card)
    try r.execute("project.switch", ["name": .string("one")], state: &s).get()
    XCTAssertEqual(s.mate, card)
    try r.execute("mate.close", state: &s).get()
    try r.execute("project.switch", ["name": .string("two")], state: &s).get()
    try r.execute("tab.reopenClosed", state: &s).get()
    XCTAssertEqual(s.mate, card); XCTAssertTrue(s.mateFocused)

    let file = dir.appending(path: "workspace.json")
    try s.save(to: file)
    XCTAssertEqual(WorkbenchState.restore(from: file, scanFiles: false, home: dir)?.mate, card)
    XCTAssertEqual(WorkbenchState.restore(from: file, scanFiles: false)?.mate, nil, "only a card")

    // Saved by a Clair whose conversations were panes: every Project and setting survives, the one shown moves to the column.
    var saved = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    saved["mate"] = nil
    var layouts = try XCTUnwrap(saved["layouts"] as? [String: Any]), two = try XCTUnwrap(layouts["two"] as? [String: Any])
    var tree = PaneTree(single: .terminal)
    let talk = tree.openAtLeft(.graph)
    let old = String(decoding: try JSONEncoder().encode(tree), as: UTF8.self).replacingOccurrences(of: "\"graph\"", with: "\"mate\"")
    two["tree"] = try JSONSerialization.jsonObject(with: Data(old.utf8))
    two["mates"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode([talk: card]))
    two["tabOrder"] = [["mate": ["_0": talk]], ["terminal": ["_0": 1]]]
    layouts["two"] = two; saved["layouts"] = layouts
    try JSONSerialization.data(withJSONObject: saved).write(to: file)
    let back = try XCTUnwrap(WorkbenchState.restore(from: file, scanFiles: false, home: dir))
    XCTAssertEqual(back.projects.map(\.name), s.projects.map(\.name)); XCTAssertEqual(back.project, "two")
    XCTAssertEqual(back.tree.leaves.map(\.kind), [.terminal]); XCTAssertEqual(back.mate, card)
  }

  /// Owner, 2026-12-23: pages and pictures open to read, every other text (Markdown too) to write in; `mode` decides otherwise.
  func testAFileOpensToReadOrToWriteIn() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    func file(_ name: String, _ data: Data = Data("x".utf8)) throws -> String {
      let url = dir.appending(path: name); try data.write(to: url); return url.resolvingSymlinksInPath().path
    }
    let md = try file("a.md"), sql = try file("q.sql"), html = try file("p.html"), svg = try file("i.SVG"), png = try file("i.png", Data([0x89, 0, 1]))
    for (path, reads) in [(md, false), (sql, false), (html, true), (svg, true), (png, true)] {
      XCTAssertEqual(CommandRegistry.readsAsPreview(path), reads, path)
      var s = WorkbenchState()
      s.openMate("/t/a.md")
      try r.execute("mate.preview", ["path": .string(path)], state: &s).get()
      XCTAssertEqual(s.previews.values.contains(path), reads, path)
      if path == md { XCTAssertFalse(s.showsRendered(s.active)) }
    }
    var s = WorkbenchState()
    func open(_ path: String, _ more: CommandInput = [:]) -> Result<CommandResult, CommandError> {
      r.execute("file.open", ["path": .string(path)].merging(more) { $1 }, state: &s)
    }
    try open(md).get(); XCTAssertTrue(s.showsRendered(s.active), "no mode: as before")
    try open(md, ["mode": .string("edit")]).get(); XCTAssertFalse(s.showsRendered(s.active))
    try open(md, ["mode": .string("preview")]).get(); XCTAssertTrue(s.showsRendered(s.active))
    try open(md, ["wait": .bool(true)]).get(); XCTAssertFalse(s.showsRendered(s.active), "someone waits for what is written")
    try open(html, ["mode": .string("edit")]).get(); XCTAssertFalse(s.previews.values.contains(html))
    try open(svg, ["mode": .string("preview")]).get(); XCTAssertTrue(s.previews.values.contains(svg))
    XCTAssertEqual(open(md, ["wait": .bool(true), "mode": .string("preview")]).failure?.code, .preconditionFailed)
    XCTAssertEqual(open(md, ["mode": .string("both")]).failure?.code, .invalidInput)
    XCTAssertEqual(try r.preflight("file.open", ["path": .string(html), "mode": .string("preview")], s).get(), .write, "a page runs its JavaScript")

    // Before the gate: a Mate's file by its type, a page only through `file.preview` and its card.
    func settled(_ path: String, _ more: CommandInput = [:], mate: Bool = true) -> WorkbenchIPCRequest {
      WorkbenchIPCRequest(command: "file.open", input: ["path": .string(path)].merging(more) { $1 }).openingMode(fromMate: mate)
    }
    XCTAssertEqual(settled(html).command, "file.preview")
    XCTAssertEqual(settled(html, ["mode": .string("preview")], mate: false).command, "file.preview")
    XCTAssertEqual(settled(svg).input["mode"], .string("preview"))
    XCTAssertNil(settled(md).input["mode"])
    for more: CommandInput in [["mode": .string("edit")], ["line": .int(3)], ["wait": .bool(true)]] {
      XCTAssertEqual(settled(html, more), WorkbenchIPCRequest(command: "file.open", input: ["path": .string(html)].merging(more) { $1 }))
    }
    XCTAssertEqual(settled(html, mate: false).command, "file.open")
  }

  func testLastPaneAndTabPreconditions() {
    var s = WorkbenchState()
    r.execute("tab.close", state: &s)
    XCTAssertNil(s.active)
    XCTAssertEqual(r.execute("tab.close", state: &s).failure?.code, .preconditionFailed)
    XCTAssertEqual(r.execute("file.save", state: &s).failure?.code, .preconditionFailed)
  }

  func testDescriptorsAndJSONRoundTrip() throws {
    XCTAssertEqual(Set(r.commands.map(\.id)).count, r.commands.count)
    let shortcuts = r.commands.compactMap(\.shortcut)
    XCTAssertEqual(Set(shortcuts).count, shortcuts.count)
    XCTAssertFalse(r.commands.first { $0.id == "settings.set" }!.aiAvailable)
    XCTAssertTrue(r.commands.first { $0.id == "state.snapshot" }!.aiAvailable)

    var s = WorkbenchState()
    r.execute("pane.splitDown", state: &s)
    let result = r.execute("state.snapshot", state: &s).success!
    let json = try JSONEncoder().encode(result)
    XCTAssertEqual(try JSONDecoder().decode(CommandResult.self, from: json), result)
    let input = try JSONDecoder().decode(CommandInput.self, from: Data(#"{"id": 2, "ratio": 0.3}"#.utf8))
    XCTAssertEqual(r.execute("pane.setRatio", input, state: &s), .success(.ok))
  }
}

extension Result {
  var success: Success? { try? get() }
  var failure: Failure? { if case .failure(let e) = self { e } else { nil } }
}

final class SettingsChoiceTests: XCTestCase {
  func testChooseAcceptsOnlyListedValuesAndRoundTrips() throws {
    let r = CommandRegistry.workbench; var s = WorkbenchState()
    XCTAssertEqual(s.choices["tabWidth"], "2")
    _ = r.execute("settings.choose", ["key": .string("tabWidth"), "value": .string("4")], state: &s)
    XCTAssertEqual(s.choices["tabWidth"], "4")
    guard case .failure = r.execute("settings.choose", ["key": .string("tabWidth"), "value": .string("3")], state: &s) else { return XCTFail("3 is not an option") }
    XCTAssertEqual(s.choices["tabWidth"], "4")
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ws-\(UUID()).json")
    try s.save(to: url); defer { try? FileManager.default.removeItem(at: url) }
    XCTAssertEqual(WorkbenchState.restore(from: url)?.choices["tabWidth"], "4")
  }

  func testScrollbackTakesAnyLineCountAndFreeValuesSurviveRestore() throws {
    let r = CommandRegistry.workbench; var s = WorkbenchState()
    XCTAssertEqual(s.choices["scrollbackLines"], "10000")
    for v in ["-1", "1000001", "1.5", "+5", "007", "abc", ""] {
      guard case .failure = r.execute("settings.choose", ["key": .string("scrollbackLines"), "value": .string(v)], state: &s) else {
        return XCTFail("\(v) is rejected")
      }
    }
    for v in ["0", "1000000", "25000"] {
      XCTAssertEqual(r.execute("settings.choose", ["key": .string("scrollbackLines"), "value": .string(v)], state: &s), .success(.ok))
    }
    _ = r.execute("settings.choose", ["key": .string("terminalFontSize"), "value": .string("15")], state: &s)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ws-\(UUID()).json")
    try s.save(to: url); defer { try? FileManager.default.removeItem(at: url) }
    let restored = WorkbenchState.restore(from: url)?.choices
    XCTAssertEqual(restored?["scrollbackLines"], "25000")
    XCTAssertEqual(restored?["terminalFontSize"], "15")  // not a preset, still restored
  }

  func testFontSizesDefaultToShippedSizesAndFontFamilyRoundTrips() throws {
    let r = CommandRegistry.workbench; var s = WorkbenchState()
    XCTAssertEqual(s.choices["editorFontSize"], "12")
    XCTAssertEqual(s.choices["terminalFontSize"], "13")
    XCTAssertEqual(r.execute("settings.font", ["key": .string("terminal"), "value": .string("Menlo")], state: &s), .success(.ok))
    // The terminal family becomes a Ghostty config line, so a newline must never get in.
    guard case .failure = r.execute("settings.font", ["key": .string("terminal"), "value": .string("Menlo\nfont-size = 99")], state: &s) else {
      return XCTFail("control characters are rejected")
    }
    XCTAssertEqual(s.fonts["terminal"], "Menlo")
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ws-\(UUID()).json")
    try s.save(to: url); defer { try? FileManager.default.removeItem(at: url) }
    XCTAssertEqual(WorkbenchState.restore(from: url)?.fonts, ["editor": "", "terminal": "Menlo"])
  }
}
