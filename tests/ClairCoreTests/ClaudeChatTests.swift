import XCTest

@testable import ClairWorkspace

#if os(macOS)
  import AppKit
  @testable import ClairAppKit
#endif

/// ADR-0035: the stream-json protocol of the Claude Code chat view, against lines captured from the real CLI
/// (`ClaudeChatFixtures`), plus the encoding of what Clair writes back.
final class ClaudeChatTests: XCTestCase {
  private func play(_ fixture: String) -> ClaudeChat.Transcript {
    var t = ClaudeChat.Transcript()
    t.sent("go")
    for line in fixture.split(separator: "\n") { t.apply(ClaudeChat.decode(String(line))) }
    return t
  }

  private func json(_ s: String) throws -> [String: Any] {
    try XCTUnwrap(JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any])
  }

  func testPlainTurnStreamsThenSettles() {
    var t = ClaudeChat.Transcript()
    t.sent("reply with ok")
    let lines = ClaudeChatFixtures.plain.split(separator: "\n").map(String.init)
    for l in lines.prefix(3) { t.apply(ClaudeChat.decode(l)) }  // init, block start, first delta
    XCTAssertEqual(t.items.last?.kind, .text("ok", streaming: true))
    XCTAssertTrue(t.running)
    for l in lines.dropFirst(3) { t.apply(ClaudeChat.decode(l)) }
    XCTAssertEqual(t.items.map(\.kind), [.user("reply with ok", images: 0), .text("ok", streaming: false)])
    XCTAssertFalse(t.running)
    XCTAssertEqual(t.session, "11111111-2222-3333-4444-555555555555")
    XCTAssertEqual(t.model, "claude-haiku-5-5")
  }

  func testToolUseWaitsOnPermissionAndAttachesItsResult() throws {
    var t = ClaudeChat.Transcript()
    t.sent("go")
    let lines = ClaudeChatFixtures.tool.split(separator: "\n").map(String.init)
    // Up to the can_use_tool request: the tool row exists, the card is pending, the turn is still running.
    let ask = try XCTUnwrap(lines.firstIndex { $0.contains("\"control_request\"") })
    for l in lines[...ask] { t.apply(ClaudeChat.decode(l)) }
    XCTAssertEqual(t.pending.count, 1)
    XCTAssertEqual(t.pending[0].tool, "Bash")
    XCTAssertEqual(t.pending[0].summary, "touch hello.txt")
    XCTAssertTrue(t.pending[0].canAlways)
    XCTAssertTrue(t.running)
    XCTAssertTrue(t.items.contains { if case .tool(let u) = $0.kind { u.name == "Bash" && u.result == nil } else { false } })
    // Nothing answers the card but an explicit decision.
    for l in lines[(ask + 1)...] { t.apply(ClaudeChat.decode(l)) }
    XCTAssertEqual(t.pending.count, 1, "an unanswered card stays pending, even after the stream moved on")
    t.decide(t.pending[0].id, .allowed)
    XCTAssertTrue(t.pending.isEmpty)
    XCTAssertTrue(t.items.contains { if case .tool(let u) = $0.kind { u.result == "(Bash completed with no output)" && !u.isError } else { false } })
    XCTAssertEqual(t.items.last?.kind, .text("done", streaming: false))
    XCTAssertFalse(t.running)
  }

  func testDeniedToolResultIsAnError() {
    let t = play(ClaudeChatFixtures.denied)
    XCTAssertTrue(t.items.contains { if case .tool(let u) = $0.kind { u.isError && u.result == "User denied" } else { false } })
    XCTAssertFalse(t.running)
  }

  func testInterruptEndsTheTurnWithoutAnErrorRow() {
    let t = play(ClaudeChatFixtures.interrupted)
    XCTAssertFalse(t.running)
    XCTAssertTrue(t.items.contains { if case .notice(_, let error) = $0.kind { !error } else { false } })
    XCTAssertFalse(t.items.contains { if case .notice(_, true) = $0.kind { true } else { false } })
  }

  func testCancelRequestAndProcessEndResolveCards() throws {
    var t = play(ClaudeChatFixtures.tool)
    XCTAssertEqual(t.pending.count, 1)
    let id = t.pending[0].id
    t.apply(.cancel(requestID: id))
    XCTAssertTrue(t.pending.isEmpty)
    var u = play(ClaudeChatFixtures.tool)
    u.ended("gone")
    XCTAssertTrue(u.pending.isEmpty)
    XCTAssertFalse(u.running)
  }

  func testNonJSONAndSubAgentLinesAreIgnored() {
    XCTAssertEqual(ClaudeChat.decode("Welcome to zsh"), .ignored)
    XCTAssertEqual(ClaudeChat.decode(#"{"type":"assistant","parent_tool_use_id":"toolu_9","message":{"content":[{"type":"text","text":"x"}]}}"#), .ignored)
  }

  // MARK: Encoding

  func testUserMessageWithTextAndImage() throws {
    let line = ClaudeChat.userMessage(text: "what is this?", images: [ClaudeChat.Image(mediaType: "image/png", base64: "QUJD")])
    XCTAssertFalse(line.contains("\n"))
    let o = try json(line)
    XCTAssertEqual(o["type"] as? String, "user")
    let message = try XCTUnwrap(o["message"] as? [String: Any])
    XCTAssertEqual(message["role"] as? String, "user")
    let blocks = try XCTUnwrap(message["content"] as? [[String: Any]])
    XCTAssertEqual(blocks.count, 2)
    XCTAssertEqual(blocks[0]["type"] as? String, "image")
    let source = try XCTUnwrap(blocks[0]["source"] as? [String: Any])
    XCTAssertEqual(source["type"] as? String, "base64")
    XCTAssertEqual(source["media_type"] as? String, "image/png")
    XCTAssertEqual(source["data"] as? String, "QUJD")
    XCTAssertEqual(blocks[1]["text"] as? String, "what is this?")
  }

  private func permission() throws -> ClaudeChat.Permission {
    let ask = try XCTUnwrap(ClaudeChatFixtures.tool.split(separator: "\n").first { $0.contains("\"control_request\"") })
    guard case .permission(let p) = ClaudeChat.decode(String(ask)) else { throw XCTSkip("not a permission") }
    return p
  }

  func testAllowEchoesTheInput() throws {
    let o = try json(ClaudeChat.response(to: permission(), .allow))
    XCTAssertEqual(o["type"] as? String, "control_response")
    let r = try XCTUnwrap(o["response"] as? [String: Any])
    XCTAssertEqual(r["subtype"] as? String, "success")
    XCTAssertEqual(r["request_id"] as? String, "551156a7-389e-4a86-a45c-be00dda870c7")
    let body = try XCTUnwrap(r["response"] as? [String: Any])
    XCTAssertEqual(body["behavior"] as? String, "allow")
    XCTAssertEqual((body["updatedInput"] as? [String: Any])?["command"] as? String, "touch hello.txt")
    XCTAssertNil(body["updatedPermissions"])
  }

  func testDenyCarriesAMessage() throws {
    let body = try XCTUnwrap(try XCTUnwrap(json(ClaudeChat.response(to: permission(), .deny))["response"] as? [String: Any])["response"] as? [String: Any])
    XCTAssertEqual(body["behavior"] as? String, "deny")
    XCTAssertFalse((body["message"] as? String ?? "").isEmpty)
    XCTAssertNil(body["updatedInput"])
  }

  func testAllowAlwaysReturnsSessionScopedRulesOnly() throws {
    let body = try XCTUnwrap(try XCTUnwrap(json(ClaudeChat.response(to: permission(), .allowAlways))["response"] as? [String: Any])["response"] as? [String: Any])
    XCTAssertEqual(body["behavior"] as? String, "allow")
    let updates = try XCTUnwrap(body["updatedPermissions"] as? [[String: Any]])
    // The capture suggested addRules (localSettings), addDirectories (session) and setMode acceptEdits: the mode is dropped,
    // and nothing is written to a settings file.
    XCTAssertEqual(updates.map { $0["type"] as? String }, ["addRules", "addDirectories"])
    XCTAssertTrue(updates.allSatisfy { $0["destination"] as? String == "session" })
  }

  func testInterruptRequest() throws {
    let o = try json(ClaudeChat.interrupt(id: "r1"))
    XCTAssertEqual(o["type"] as? String, "control_request")
    XCTAssertEqual(o["request_id"] as? String, "r1")
    XCTAssertEqual((o["request"] as? [String: Any])?["subtype"] as? String, "interrupt")
  }

  func testArguments() {
    XCTAssertEqual(ClaudeChat.arguments(session: "abc", resume: false).suffix(2), ["--session-id", "abc"])
    XCTAssertEqual(ClaudeChat.arguments(session: "abc", resume: true).suffix(2), ["--resume", "abc"])
    XCTAssertTrue(ClaudeChat.arguments(session: "abc", resume: true).contains("stdio"))
    // A live terminal's conversation is branched, never written from two processes (claude 2.1.327 requires
    // --fork-session for --session-id with --resume).
    XCTAssertEqual(ClaudeChat.arguments(session: "new", resume: false, fork: "old").suffix(5), ["--resume", "old", "--fork-session", "--session-id", "new"])
  }

  func testEditPermissionShowsAShortDiff() {
    let d = ClaudeChat.describe(tool: "Edit", input: ["file_path": "/p/a.swift", "old_string": "a\nb", "new_string": "c"])
    XCTAssertEqual(d.summary, "/p/a.swift")
    XCTAssertEqual(d.detail, "/p/a.swift\n- a\n- b\n+ c")
  }

  // MARK: Command and palette

  func testAgentChatCommandOpensAPaneAndRejectsABadSessionID() {
    var s = WorkbenchState()
    XCTAssertEqual(CommandRegistry.workbench.execute("agent.chat", ["resume": .string("a b; rm")], confirmed: true, state: &s).failureCode, .preconditionFailed)
    guard case .success(.text(let id)) = CommandRegistry.workbench.execute("agent.chat", ["resume": .string("abc-123")], confirmed: true, state: &s) else {
      return XCTFail("agent.chat did not run")
    }
    XCTAssertEqual(id, "abc-123")
    // ADR-0036: its own pane beside the focused one, focused, mapped to the session; a titlebar tab of its own.
    let pane = s.tree.focused
    XCTAssertEqual(s.tree.leaves.first { $0.id == pane }?.kind, .chat)
    XCTAssertEqual(s.chats, [pane: "abc-123"])
    XCTAssertEqual(s.selectedTitlebarTab, .chat(pane))
    // The same session again only takes focus.
    s.tree.focus(s.tree.leaves[0].id)
    _ = CommandRegistry.workbench.execute("agent.chat", ["resume": .string("abc-123")], confirmed: true, state: &s)
    XCTAssertEqual(s.tree.focused, pane)
    XCTAssertEqual(s.tree.leaves.filter { $0.kind == .chat }.count, 1)
    // Closing the pane forgets the session.
    _ = CommandRegistry.workbench.execute("pane.close", [:], confirmed: true, state: &s)
    XCTAssertTrue(s.chats.isEmpty)
    // fork: a new id for the branched conversation; never the terminal's own id; exclusive with resume.
    guard case .success(.text(let forked)) = CommandRegistry.workbench.execute("agent.chat", ["fork": .string("abc-123")], confirmed: true, state: &s) else {
      return XCTFail("agent.chat fork did not run")
    }
    XCTAssertNotEqual(forked, "abc-123")
    XCTAssertEqual(CommandRegistry.workbench.execute("agent.chat", ["fork": .string("x;y")], confirmed: true, state: &s).failureCode, .preconditionFailed)
    XCTAssertEqual(CommandRegistry.workbench.execute("agent.chat", ["fork": .string("abc-123"), "resume": .string("abc-123")], confirmed: true, state: &s).failureCode, .preconditionFailed)
  }

  func testAgentChatIsExternalAndNotAIAvailable() throws {
    let c = try XCTUnwrap(CommandRegistry.workbench.commands.first { $0.id == "agent.chat" })
    XCTAssertEqual(c.risk, .external)
    XCTAssertFalse(c.aiAvailable)
    XCTAssertEqual(c.shortcut, "⌃⌘N")
  }

  #if os(macOS)
    func testReturnKeyRule() {
      XCTAssertEqual(ChatReturnKey.action(hasMarkedText: true, shift: false), .commit, "IME composing: Return only commits")
      XCTAssertEqual(ChatReturnKey.action(hasMarkedText: true, shift: true), .commit)
      XCTAssertEqual(ChatReturnKey.action(hasMarkedText: false, shift: false), .send)
      XCTAssertEqual(ChatReturnKey.action(hasMarkedText: false, shift: true), .newline)
    }

    func testPastedTIFFBecomesPNGAndTextStaysText() throws {
      let pb = NSPasteboard(name: NSPasteboard.Name("clair.chat.test." + UUID().uuidString))
      let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { r in NSColor.red.setFill(); r.fill(); return true }
      pb.clearContents()
      pb.setData(try XCTUnwrap(image.tiffRepresentation), forType: .tiff)
      let png = try XCTUnwrap(ChatImage.from(pb))
      XCTAssertEqual(png.mediaType, "image/png")
      let data = try XCTUnwrap(Data(base64Encoded: png.base64))
      XCTAssertEqual(Array(data.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
      pb.clearContents()
      pb.setString("hello", forType: .string)
      XCTAssertNil(ChatImage.from(pb))
    }
  #endif
}

private extension Result {
  var failureCode: CommandError.Code? { if case .failure(let e) = self, let e = e as? CommandError { e.code } else { nil } }
}
