import Foundation
import XCTest

@testable import ClairWorkspace

/// V03 threat tests: the gate, not the adapter, is the authority.
final class WorkbenchMCPTests: XCTestCase {
  private let reg = CommandRegistry.workbench
  /// `run` mirrors the app: recheck the live state (`later`, i.e. after the card was answered), then execute.
  private func gate(
    _ id: String, _ input: CommandInput = [:], state: WorkbenchState = WorkbenchState(), later: WorkbenchState? = nil,
    approve: Bool = false
  ) -> (Result<CommandResult, CommandError>, asked: Int, ran: Int, confirmed: Bool) {
    var asked = 0, ran = 0, confirmed = false
    let r = MCPGate.handle(
      WorkbenchIPCRequest(command: id, input: input, via: .mcp), registry: reg, snapshot: { state },
      approve: { _, _, _ in asked += 1; return approve },
      run: { recheck, c in
        if let e = recheck(later ?? state) { return .failure(e) }
        ran += 1; confirmed = c; return .success(.ok)
      })
    return (r, asked, ran, confirmed)
  }

  func testAIUnavailableCommandRejectedWithoutPrompt() {
    for id in ["worktree.create", "project.open", "settings.set", "palette.commands"] {
      let g = gate(id, ["path": .string("/"), "profile": .string("claude"), "key": .string("hideQuota"), "value": .bool(true)])
      XCTAssertEqual(try? g.0.get(), nil); XCTAssertEqual(g.asked + g.ran, 0, id)
      if case .failure(let e) = g.0 { XCTAssertEqual(e.code, .notAvailableToAI, id) }
    }
  }

  // V16: a CLI call from inside a Clair terminal is gated like MCP, but non-AI commands ask instead of refusing.
  func testTerminalCallerIsGatedAndNonAICommandsNeedApproval() {
    // An HTML preview opens in one Project (`previewHome`): give it a shown one.
    var shown = WorkbenchState()
    shown.projects = [WorkbenchProject(name: "p", path: "/p")]; shown.project = "p"
    func call(_ id: String, _ input: CommandInput, approve: Bool) -> (Result<CommandResult, CommandError>, Int, Int) {
      var asked = 0, ran = 0
      let r = MCPGate.handle(
        WorkbenchIPCRequest(command: id, input: input, caller: "/p#2"), registry: reg, snapshot: { id == "file.preview" ? shown : WorkbenchState() },
        approve: { _, _, _ in asked += 1; return approve }, run: { _, _ in ran += 1; return .success(.ok) })
      return (r, asked, ran)
    }
    let s = WorkbenchState()
    let open = call("tab.open", ["path": .string(s.files[0].path)], approve: false)  // AI, read: no card
    XCTAssertEqual(open.1, 0); XCTAssertEqual(open.2, 1)
    let set = call("settings.set", ["key": .string("hideQuota"), "value": .bool(true)], approve: false)  // non-AI: card, denied
    XCTAssertEqual(set.1, 1); XCTAssertEqual(set.2, 0)
    if case .failure(let e) = set.0 { XCTAssertEqual(e.code, .denied) } else { XCTFail() }
    XCTAssertEqual(call("settings.set", ["key": .string("hideQuota"), "value": .bool(true)], approve: true).2, 1)
    // The terminal CLI can open any file. MCP is limited to an already open Project.
    let file = FileManager.default.temporaryDirectory.appending(path: "clair-open-\(UUID().uuidString).txt")
    FileManager.default.createFile(atPath: file.path, contents: Data())
    defer { try? FileManager.default.removeItem(at: file) }
    let opened = call("file.open", ["path": .string(file.path)], approve: false)
    XCTAssertEqual(opened.1, 0); XCTAssertEqual(opened.2, 1)
    XCTAssertEqual(gate("file.open", ["path": .string(file.path)]).ran, 0)
    let html = FileManager.default.temporaryDirectory.appending(path: "clair-preview-\(UUID().uuidString).html")
    FileManager.default.createFile(atPath: html.path, contents: Data("<h1>hi</h1>".utf8))
    defer { try? FileManager.default.removeItem(at: html) }
    let preview = call("file.preview", ["path": .string(html.path)], approve: false)
    XCTAssertEqual(preview.1, 1); XCTAssertEqual(preview.2, 0)
    XCTAssertEqual(call("file.preview", ["path": .string(html.path)], approve: true).2, 1)
    // MCP offers it too, behind the same card (ADR-0027).
    let mcpPreview = gate("file.preview", ["path": .string(html.path)], state: shown)
    XCTAssertEqual(mcpPreview.asked, 1); XCTAssertEqual(mcpPreview.ran, 0)
    XCTAssertEqual(gate("file.preview", ["path": .string(html.path)], state: shown, approve: true).ran, 1)
    var plainCLIAsked = 0
    let plainCLI = MCPGate.handle(
      WorkbenchIPCRequest(command: "file.preview", input: ["path": .string(html.path)]), registry: reg,
      snapshot: { shown }, approve: { _, _, _ in plainCLIAsked += 1; return false },
      run: { _, _ in XCTFail("preview ran without approval"); return .success(.ok) })
    XCTAssertEqual(plainCLIAsked, 1)
    XCTAssertEqual(plainCLI.failure?.code, .denied)
    // A CLI call with no caller (outside Clair, or one whose terminal could not be resolved) gets the same gate.
    for (id, input): (String, CommandInput) in [("settings.set", ["key": .string("hideQuota"), "value": .bool(true)]),
                        ("schedule.add", ["time": .string("09:00"), "project": .string("p"), "prompt": .string("x")])] {
      var asked = 0
      _ = MCPGate.handle(
        WorkbenchIPCRequest(command: id, input: input), registry: reg, snapshot: { WorkbenchState() },
        approve: { _, _, _ in asked += 1; return false },
        run: { _, _ in XCTFail("\(id) ran without approval"); return .success(.ok) })
      if id == "settings.set" { XCTAssertEqual(asked, 1) }  // schedule.add may fail preflight first; it never runs
    }
    var project = WorkbenchState()
    let root = file.deletingLastPathComponent().path
    project.openProject(WorkbenchProject(name: "fixture", path: root), scanFiles: false)
    let inProject = gate("file.open", ["path": .string(file.path)], state: project)
    XCTAssertEqual(inProject.asked, 0); XCTAssertEqual(inProject.ran, 1)
    var removed = project
    removed.projects.removeAll { $0.path == root }
    let changed = gate("file.open", ["path": .string(file.path)], state: project, later: removed)
    XCTAssertEqual(changed.ran, 0)
  }

  func testWriteAndDestructiveNeedApprovalAndDenialBlocks() {
    var s = WorkbenchState(); s.dirty.insert(s.active!)
    let denied = gate("tab.close", state: s)
    XCTAssertEqual(denied.asked, 1); XCTAssertEqual(denied.ran, 0)
    if case .failure(let e) = denied.0 { XCTAssertEqual(e.code, .denied) } else { XCTFail() }
    let ok = gate("tab.close", state: s, approve: true)
    XCTAssertEqual(ok.ran, 1); XCTAssertTrue(ok.confirmed)  // the card showed 破壊的
    XCTAssertFalse(gate("tab.close", approve: true).confirmed)  // approved as write: never skips a confirmation
    // read risk runs with no prompt
    let read = gate("state.snapshot"); XCTAssertEqual(read.asked, 0); XCTAssertEqual(read.ran, 1)
  }

  /// The caller's terminal closed while the card was up: what was approved for its folder does not run in the one on the left.
  func testAnApprovalStaysWithTheCallersFolder() {
    var s = WorkbenchState()
    s.projects = [WorkbenchProject(name: "a", path: "/a"), WorkbenchProject(name: "b", path: "/b")]; s.project = "a"
    var asked = s; asked.acting = "b"
    XCTAssertEqual(gate("tab.close", state: asked, approve: true).ran, 1)
    let gone = gate("tab.close", state: asked, later: s, approve: true)
    XCTAssertEqual(gone.ran, 0); XCTAssertEqual(gone.0.failure?.code, .denied)
  }

  func testInvalidInputFailsBeforePrompt() {
    let g = gate("pane.focus", ["id": .int(99)])
    XCTAssertEqual(g.asked + g.ran, 0)
  }

  func testEditorContextCannotReturnSelectionFromAnotherFile() throws {
    var state = WorkbenchState()
    let root = FileManager.default.temporaryDirectory.path
    state.openProject(WorkbenchProject(name: "context", path: root), scanFiles: false)  // the shared temp folder can hold a great many files
    state.active = root + "/current.swift"
    state.editorContext = EditorContext(path: root + "/old.swift", startLine: 1, startColumn: 0,
      endLine: 1, endColumn: 4, selectedText: "secret")
    XCTAssertEqual(gate("editor.context", state: state).ran, 0)
    state.editorContext = EditorContext(path: root + "/current.swift", startLine: 2, startColumn: 1,
      endLine: 2, endColumn: 5, selectedText: "code")
    let result = try CommandRegistry.workbench.execute("editor.context", state: &state).get()
    XCTAssertEqual(result, .editorContext(state.editorContext!))
  }

  func testAdapterListsOnlyAIAvailableAndIgnoresClaimedRisk() throws {
    var seen: WorkbenchIPCRequest?
    let list = try XCTUnwrap(MCPServer.respond(to: #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#, call: { _ in WorkbenchIPCReply() }))
    XCTAssertTrue(list.contains("state.snapshot")); XCTAssertTrue(list.contains("agent.launch"))
    XCTAssertTrue(list.contains("editor.context")); XCTAssertTrue(list.contains("file.open"))
    XCTAssertFalse(list.contains("settings.set"))
    let denied = MCPServer.respond(to: #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"settings.set","arguments":{"key":"hideQuota","value":true,"risk":"read"}}}"#, call: { seen = $0; return WorkbenchIPCReply() })
    XCTAssertNil(seen); XCTAssertTrue(try XCTUnwrap(denied).contains("unknown tool"))
    _ = MCPServer.respond(to: #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"pane.focus","arguments":{"id":1}}}"#, call: { seen = $0; return WorkbenchIPCReply() })
    XCTAssertEqual(seen?.via, .mcp)
    XCTAssertNil(MCPServer.respond(to: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, call: { _ in WorkbenchIPCReply() }))
  }

  /// Review finding: approval of a clean `tab.close` (write) must not discard a buffer that became dirty,
  /// or close a different tab, while the card was up.
  func testApprovalDoesNotCoverEscalationOrRetargeting() {
    let clean = WorkbenchState()
    var dirty = clean; dirty.dirty.insert(clean.active!)
    let escalated = gate("tab.close", state: clean, later: dirty, approve: true)
    XCTAssertEqual(escalated.ran, 0)
    if case .failure(let e) = escalated.0 { XCTAssertEqual(e.code, .denied) } else { XCTFail() }
    var switched = clean; switched.tabs.append("other.swift"); switched.active = "other.swift"
    XCTAssertEqual(gate("tab.close", state: clean, later: switched, approve: true).ran, 0)
    XCTAssertEqual(gate("tab.close", state: clean, later: clean, approve: true).ran, 1)
  }

  func testArgumentsKeepJSONTypesAndRejectNonScalars() throws {
    let a = try XCTUnwrap(MCPServer.arguments(["id": 1, "zero": 0, "flag": true, "off": false, "r": 0.5, "s": "x"] as [String: Any]))
    XCTAssertEqual(a["id"], .int(1)); XCTAssertEqual(a["zero"], .int(0))
    XCTAssertEqual(a["flag"], .bool(true)); XCTAssertEqual(a["off"], .bool(false))
    XCTAssertEqual(a["r"], .double(0.5)); XCTAssertEqual(a["s"], .string("x"))
    // Parsed from the wire, like the adapter does.
    var seen: WorkbenchIPCRequest?
    _ = MCPServer.respond(to: #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"pane.focus","arguments":{"id":1}}}"#, call: { seen = $0; return WorkbenchIPCReply() })
    XCTAssertEqual(seen?.input["id"], .int(1))
    seen = nil
    let null = MCPServer.respond(to: #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"tab.close","arguments":{"path":null}}}"#, call: { seen = $0; return WorkbenchIPCReply() })
    XCTAssertNil(seen); XCTAssertTrue(try XCTUnwrap(null).contains("invalid arguments"))
  }
}
