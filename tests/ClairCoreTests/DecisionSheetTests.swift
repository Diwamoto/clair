import Foundation
import Testing

@testable import ClairWorkspace

@Suite struct DecisionSheetTests {
  private static func card() throws -> String {
    let dir = URL.temporaryDirectory.appending(path: "clair-ask-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir.appending(path: "c"), withIntermediateDirectories: true)
    try Data("<p>a</p>".utf8).write(to: dir.appending(path: "c/a.html"))
    try Data("<p>x</p>".utf8).write(to: dir.appending(path: "outside.html"))
    return dir.appending(path: "c.md").path
  }

  @Test(arguments: [
    (#"{"questions":[]}"#, "1 to"),
    (#"{"questions":[{"id":"a","prompt":"p","options":[{"id":"x","label":"X"}]},{"id":"a","kind":"text","prompt":"p"}]}"#, "unique"),
    (#"{"questions":[{"id":"a","kind":"single","prompt":"p"}]}"#, "needs options"),
    (#"{"questions":[{"id":"a","kind":"text","prompt":"p","options":[{"id":"x","label":"X"}]}]}"#, "takes no options"),
    (#"{"questions":[{"id":"a","prompt":"p","options":[{"id":"x","label":"X"}],"recommended":"y"}]}"#, "recommended"),
    (#"{"questions":[{"id":"a","prompt":"p","options":[{"id":"x","label":"X","html":"../outside.html"}]}]}"#, "is not a file"),
    (#"{"questions":[{"id":"a","prompt":"p","options":[{"id":"x","label":"X","html":"missing.html"}]}]}"#, "is not a file"),
    (#"{"questions":[{"id":"a","kind":"text","prompt":"p","html":"../outside.html"}]}"#, "is not a file"),
    ("not json", "must be JSON"),
  ])
  func rejects(json: String, why: String) throws {
    let card = try Self.card()
    do throws(CommandError) { _ = try DecisionSheet.validate(json, card: card); Issue.record("accepted: \(json)") }
    catch { #expect(error.message.contains(why), "\(json): \(error.message)") }
  }

  @Test func backgroundIsKept() throws {
    let card = try Self.card()
    try DecisionSheet.validate(#"{"background":"そもそも","questions":[{"id":"q","kind":"text","prompt":"?"}]}"#, card: card).save(card: card)
    #expect(DecisionSheet.load(card: card)?.background == "そもそも")
  }

  @Test func answeringWithANoteKeepsItInTheSummary() throws {
    let card = try Self.card(), r = CommandRegistry.workbench
    try DecisionSheet.validate(#"{"questions":[{"id":"q","kind":"text","prompt":"?"}]}"#, card: card).save(card: card)
    var s = WorkbenchState()
    #expect(throws: CommandError.self) {
      try r.execute("ask.answer", ["card": .string(card), "answers": .string("{}"), "notes": .string(#"{"zz":"x"}"#)], confirmed: true, state: &s).get()
    }
    _ = try r.execute("ask.answer", ["card": .string(card), "answers": .string("{}"), "notes": .string(#"{"q":" 理由 "}"#)],
                      confirmed: true, state: &s).get()
    #expect(try #require(DecisionSheet.load(card: card)).summary.contains("— 補足: 理由"))
  }

  @Test func wordsWithNoOptionPickedAreTheOwnersOwnAnswer() throws {
    let card = try Self.card(), r = CommandRegistry.workbench
    try DecisionSheet.validate(#"{"questions":[{"id":"q","prompt":"?","options":[{"id":"a","label":"A"},{"id":"b","label":"B"}]}]}"#, card: card).save(card: card)
    var s = WorkbenchState()
    _ = try r.execute("ask.answer", ["card": .string(card), "answers": .string(#"{"q":[]}"#), "notes": .string(#"{"q":"C にする"}"#)],
                      confirmed: true, state: &s).get()
    let loaded = try #require(DecisionSheet.load(card: card))
    #expect(loaded.state == .answered && loaded.summary == "1. ? → 自分の答え: C にする")
  }

  @Test func dismissingSetsTheSheetAsideUnanswered() throws {
    let card = try Self.card(), r = CommandRegistry.workbench
    try DecisionSheet.validate(#"{"questions":[{"id":"q","kind":"text","prompt":"?"}]}"#, card: card).save(card: card)
    var s = WorkbenchState()
    _ = try r.execute("ask.dismiss", ["card": .string(card)], confirmed: true, state: &s).get()
    #expect(DecisionSheet.load(card: card)?.state == .dismissed && !DecisionSheet.pending(card: card))
    #expect(!FileManager.default.fileExists(atPath: DecisionSheet.folder(card: card) + "/decisions.md"), "not a decision")
    #expect(throws: CommandError.self) { try r.execute("ask.dismiss", ["card": .string(card)], confirmed: true, state: &s).get() }
  }

  @Test func acceptsAndAnswers() throws {
    let card = try Self.card()
    let json = #"{"title":"T","questions":[{"id":"how","prompt":"この方式で進めます","options":[{"id":"a","label":"A","html":"a.html"},{"id":"b","label":"B"}],"recommended":"a"},{"id":"tags","kind":"multi","prompt":"どれ","options":[{"id":"x","label":"X"},{"id":"y","label":"Y"}],"recommended":["x","y"]},{"id":"note","kind":"text","prompt":"文言","html":"a.html"}]}"#
    var sheet = try DecisionSheet.validate(json, card: card)
    #expect(sheet.questions[0].options?[0].html?.hasSuffix("/c/a.html") == true && sheet.questions[0].options?[0].html?.hasPrefix("/") == true)
    #expect(sheet.questions[1].recommended == ["x", "y"])
    #expect(sheet.questions[2].html?.hasSuffix("/c/a.html") == true && sheet.questions[2].html?.hasPrefix("/") == true)
    try sheet.save(card: card)
    #expect(DecisionSheet.pending(card: card))

    var loaded = try #require(DecisionSheet.load(card: card))
    do { _ = try loaded.checked(["how": ["a", "b"]]); Issue.record("two picks on a single question") } catch {}
    do { _ = try loaded.checked(["how": ["z"]]); Issue.record("an unknown option") } catch {}
    try loaded.answer(["how": ["b"], "tags": ["x", "y"], "note": [" "]], comment: "急ぎ", card: card)
    #expect(!DecisionSheet.pending(card: card))
    #expect(loaded.summary == "1. この方式で進めます → B\n2. どれ → X / Y\n3. 文言 → (回答なし — agent が決める)\nコメント: 急ぎ")
    #expect(!loaded.reply(card: card).contains("\n"))
    let log = try String(contentsOfFile: DecisionSheet.folder(card: card) + "/decisions.md", encoding: .utf8)
    #expect(log.hasPrefix("# 判断の記録") && log.contains("2. どれ → X / Y"))
    do { try loaded.answer([:], comment: nil, card: card); Issue.record("answered twice") } catch {}
  }

  @Test func aSymlinkedCardFolderGetsNoPreview() throws {
    let card = try Self.card()
    let elsewhere = URL(fileURLWithPath: (card as NSString).deletingLastPathComponent).appending(path: "linked.md").path
    try FileManager.default.createSymbolicLink(atPath: DecisionSheet.folder(card: elsewhere), withDestinationPath: DecisionSheet.folder(card: card))
    let json = #"{"questions":[{"id":"a","prompt":"p","options":[{"id":"x","label":"X","html":"a.html"}]}]}"#
    _ = try DecisionSheet.validate(json, card: card)
    do throws(CommandError) { _ = try DecisionSheet.validate(json, card: elsewhere); Issue.record("previewed through a symlinked folder") }
    catch { #expect(error.message.contains("is not a file")) }
  }

  @Test func aPendingSheetHoldsTheCard() throws {
    let card = try Self.card()
    try DecisionSheet.validate(#"{"questions":[{"id":"q","kind":"text","prompt":"?"}]}"#, card: card).save(card: card)
    let c = WorkbenchState().board([ClairTodo(path: card, title: "c").with { $0.agent = "/gone#1" }]).cards.first
    #expect(c?.state == .blocked && c?.asking == 1)
    // A reported card asking again waits on the owner.
    let reported = WorkbenchState().board([ClairTodo(path: card, title: "c").with { $0.result = "ok"; $0.doneAt = ISO8601DateFormatter().string(from: .now) }]).cards.first
    #expect(reported?.state == .blocked && reported?.asking == 1)
  }

  /// ADR-0041: one question at a time; a consult waits at the end, a send-back leaves the queue until rewritten.
  @Test func oneQuestionAtATime() throws {
    let card = try Self.card()
    let json = #"{"questions":[{"id":"a","prompt":"A?","context":"now","impact":"x","options":[{"id":"x","label":"X"},{"id":"y","label":"Y"}],"recommended":"x","reason":"r"},{"id":"b","prompt":"B?","options":[{"id":"x","label":"X"}]},{"id":"c","prompt":"C?","options":[{"id":"x","label":"X"}]}]}"#
    var sheet = try DecisionSheet.validate(json, card: card)
    try sheet.save(card: card)
    #expect(sheet.current?.id == "a" && sheet.owed == 3 && sheet.questions[0].reason == "r" && sheet.questions[0].impact == "x")

    let line = try sheet.consult("a", text: "why\nX?", card: card)
    #expect(!line.contains("\n") && line.contains("clair ask reply") && line.contains("why X?"))
    #expect(sheet.questions.map(\.id) == ["b", "c", "a"] && sheet.current?.id == "b" && sheet.owed == 2)
    try sheet.reply("a", text: "because", revised: nil, card: card)
    #expect(sheet.questions.last?.status == .replied && sheet.questions.last?.thread.map(\.owner) == [true, false])

    let back = try sheet.sendBack("b", reason: "前提が違う", delegate: false, card: card)
    #expect(back.contains("[判断シートの差し戻し]") && back.contains("revised=") && sheet.current?.id == "c")
    do { _ = try sheet.consult("b", text: "x", card: card); Issue.record("consulted a sent-back question") } catch {}
    do { try sheet.reply("b", text: "x", revised: #"{"prompt":"B2?","options":[]}"#, card: card); Issue.record("an invalid rewrite") } catch {}
    try sheet.reply("b", text: "直しました", revised: #"{"prompt":"B2?","options":[{"id":"z","label":"Z"}]}"#, card: card)
    #expect(sheet.questions.last?.id == "b" && sheet.questions.last?.prompt == "B2?" && sheet.questions.last?.status == .open)

    try sheet.answer(["c": ["x"]], comment: nil, card: card)
    #expect(sheet.state == .pending && sheet.questions.first { $0.id == "c" }?.status == .answered)
    #expect(sheet.reply(card: card, of: ["c"]).contains("C? → X") && !sheet.reply(card: card, of: ["c"]).contains("A?"))
    do { try sheet.answer(["c": ["x"]], comment: nil, card: card); Issue.record("answered c twice") } catch {}
    #expect(try sheet.sendBack("a", reason: "", delegate: true, card: card).contains("任せる(agent が決める)"))
    try sheet.answer(["b": ["z"]], comment: nil, card: card)
    #expect(sheet.state == .answered && sheet.owed == 0)

    let saved = try #require(DecisionSheet.load(card: card))
    #expect(saved.questions.first { $0.id == "b" }?.thread.count == 2 && saved.state == .answered)
    let log = try String(contentsOfFile: DecisionSheet.folder(card: card) + "/decisions.md", encoding: .utf8)
    #expect(log.contains("C? → X") && log.contains("A? → 任せる") && log.contains("B2? → Z"))
  }

  @Test func theOwnerConsultsAndSendsBackThroughCommands() throws {
    let card = try Self.card(), r = CommandRegistry.workbench
    try DecisionSheet.validate(#"{"questions":[{"id":"a","prompt":"A?","options":[{"id":"x","label":"X"}]},{"id":"b","prompt":"B?","options":[{"id":"x","label":"X"}]}]}"#, card: card).save(card: card)
    var s = WorkbenchState()
    let v = s.decisionSheetVersion
    _ = try r.execute("ask.consult", ["card": .string(card), "question": .string("a"), "text": .string("?")], confirmed: true, state: &s).get()
    #expect(s.decisionSheetVersion == v + 1 && DecisionSheet.load(card: card)?.current?.id == "b")
    _ = try r.execute("ask.return", ["card": .string(card), "question": .string("b"), "delegate": .bool(true)], confirmed: true, state: &s).get()
    // Only the agent that asked replies; nobody here asked.
    #expect(throws: CommandError.self) {
      try r.execute("ask.reply", ["card": .string(card), "question": .string("a"), "text": .string("x")], state: &s).get()
    }
    #expect(r.commands.first { $0.id == "ask.consult" }?.aiAvailable == false && r.commands.first { $0.id == "ask.return" }?.aiAvailable == false)
    // The board counts only what waits on the owner: a waits on the agent, b is settled.
    let c = WorkbenchState().board([ClairTodo(path: card, title: "c").with { $0.agent = "/gone#1" }]).cards.first
    #expect(c?.asking == 0 && c?.state != .blocked)
  }
}
