import XCTest

@testable import ClairWorkspace

final class MateTests: XCTestCase {
  private func card(_ name: String, _ state: TodoBoardCard.State, project: String? = "clair", doneAt: Date? = nil) -> TodoBoardCard {
    TodoBoardCard(todo: ClairTodo(path: "/t/\(name).md", title: name), project: project, pane: nil, state: state, doneAt: doneAt)
  }

  func testNameAndFace() {
    // The canvas's names (gen6 MATE): the Project name's hash into the same list.
    XCTAssertEqual(["clair", "house", "life", "work", "homelab"].map { Mate.name($0) }, ["Sage", "Nova", "Nell", "Otto", "Fig"])
    XCTAssertEqual(Mate.name(nil), "Mate")
    XCTAssertEqual(Mate.name("none"), "Mate")
    // Same FNV-1a as the design system's nameHash (bundle.src.js): "Clair Mate" etc.
    XCTAssertEqual(Mate.hash(""), 2166136261)
    XCTAssertEqual(Mate.hash("a"), 0xe40c292c)
    XCTAssertEqual(Mate.hash("Clair Mate"), 565090343)  // node: nameHash("Clair Mate")
    // The canvas hashes the Project name: clair round-6 faces.
    XCTAssertEqual(Mate.eyeShape("clair"), 2)
    XCTAssertEqual(Mate.eyeShape("house"), 0)
    XCTAssertEqual(Mate.fallbackColor("homelab"), "red")
    XCTAssertEqual(Mate.face(.unreported), .fail)
    XCTAssertEqual(Mate.face(.blocked), .ask)
  }

  func testReplies() {
    let d = Date()
    func m(_ role: String, _ text: String = "x") -> AgentHistory.Message { .init(id: UUID().uuidString, role: role, text: text, date: d) }
    // The opening, the Mate's run (narration folds into progress, its last text is the reply), the owner, another reply.
    let log = [m("user"), m("assistant"), m("tool"), m("assistant"), m("user"), m("user", "[Skill loaded x]"), m("assistant")]
    XCTAssertEqual(Mate.replies(log, status: false), 3)
    XCTAssertEqual(Mate.replies(log, status: true), 4)
    XCTAssertEqual(Mate.replies([m("user"), m("tool")], status: false), 0)
    XCTAssertEqual(Mate.replies([], status: true), 1)
  }

  func testReplyTallyReadsOnlyWhatTheTranscriptGained() throws {
    let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let dir = home.appending(path: ".claude/projects/-p"), file = dir.appending(path: "s.jsonl")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: home) }
    var n = 0
    func row(_ role: String, _ text: String, extra: String = "") -> String {
      n += 1
      return #"{"type":"\#(role)","uuid":"u\#(n)","timestamp":"2026-12-22T09:00:\#(String(format: "%02d", n)).000Z",\#(extra)"message":{"content":[{"type":"text","text":"\#(text)"}]}}"# + "\n"
    }
    func write(_ text: String) throws {
      try text.write(to: file, atomically: false, encoding: .utf8)
      try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(text.utf8.count))], ofItemAtPath: file.path)
    }
    /// What the list showed before: the whole file, read again.
    func check(_ tally: AgentHistoryReader.ReplyTally, _ replies: Int, line: UInt = #line) {
      let whole = AgentHistoryReader.transcript(file: file, provider: .claude)
      XCTAssertEqual(tally.replies, replies, line: line)
      XCTAssertEqual(tally.replies, Mate.replies(whole, status: false), line: line)
      XCTAssertEqual(tally.lastSaid, Mate.lastSaid(whole), line: line)
      XCTAssertEqual(tally.lastWord, whole.last { $0.role == "assistant" }?.date, line: line)
    }
    var tally = AgentHistoryReader.ReplyTally()
    XCTAssertFalse(tally.update(session: "s", home: home), "no transcript yet")
    var text = row("user", "ask") + row("assistant", "narration")
    try write(text)
    XCTAssertTrue(tally.update(session: "s", home: home)); check(tally, 1)
    XCTAssertFalse(tally.update(session: "s", home: home), "unchanged")
    // The same run goes on in the next look: still one reply. A subagent's words are not the Mate's.
    text += row("assistant", "answer") + row("assistant", "sub", extra: #""isSidechain":true,"#)
    try write(text)
    XCTAssertTrue(tally.update(session: "s", home: home)); check(tally, 1)
    // A line caught half written is read once it is whole.
    let next = row("user", "more") + row("assistant", "done")
    try write(text + next.dropLast(20))
    XCTAssertTrue(tally.update(session: "s", home: home))
    XCTAssertEqual(tally.replies, 2)
    text += next
    try write(text)
    XCTAssertTrue(tally.update(session: "s", home: home)); check(tally, 3)
    // Claude Code compacted the conversation: its summary is a "user" row, but nobody said it.
    text += row("user", "This session is being continued", extra: #""isCompactSummary":true,"#)
    try write(text)
    XCTAssertTrue(tally.update(session: "s", home: home)); check(tally, 3)
    XCTAssertFalse(AgentHistoryReader.transcript(file: file, provider: .claude).contains { $0.text.contains("being continued") })
    // Rewritten shorter: counted from the start again.
    text = row("user", "ask") + row("assistant", "a") + row("user", "b")
    try write(text)
    XCTAssertTrue(tally.update(session: "s", home: home)); check(tally, 2)
  }

  func testLastSaid() {
    func m(_ role: String, _ t: Double, _ text: String = "x") -> AgentHistory.Message {
      .init(id: UUID().uuidString, role: role, text: text, date: Date(timeIntervalSince1970: t))
    }
    // The opening is the request, not a reply; a loaded skill is not the owner's word.
    XCTAssertNil(Mate.lastSaid([m("user", 1), m("assistant", 2)]))
    XCTAssertEqual(Mate.lastSaid([m("user", 1), m("assistant", 2), m("user", 3), m("assistant", 4), m("user", 5, "[Skill loaded x]")]),
                   Date(timeIntervalSince1970: 3))
  }

  func testUnread() {
    let seen = Mate.seen("/t/old.md\n/t/done.md\t3\n/t/run.md\t2\n/t/ask.md\t0")
    XCTAssertEqual(seen["/t/done.md"], .some(3))
    XCTAssertEqual(seen["/t/old.md"], .some(nil))
    // Never opened: a finished one, or one the Mate has said something in.
    XCTAssertTrue(Mate.unread(card("new", .done), replies: 1, seen: seen))
    XCTAssertTrue(Mate.unread(card("fresh", .running), replies: 1, seen: seen))
    XCTAssertFalse(Mate.unread(card("fresh", .running), replies: 0, seen: seen))
    // Opened: only new words since. A bare path (the old list) is read.
    XCTAssertFalse(Mate.unread(card("done", .done), replies: 3, seen: seen))
    XCTAssertTrue(Mate.unread(card("done", .done), replies: 5, seen: seen))
    XCTAssertTrue(Mate.unread(card("run", .running), replies: 3, seen: seen))
    XCTAssertFalse(Mate.unread(card("old", .done), replies: 9, seen: seen))
    // What waits on the owner has its own frame.
    XCTAssertFalse(Mate.unread(card("ask", .blocked), replies: 4, seen: seen))
  }

  func testRecent() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let cards = [card("old", .done), card("ask", .blocked), card("new", .running), card("never", .idle)]
    let at = ["old": -3600.0, "ask": -60, "new": -5]
    XCTAssertEqual(Mate.recent(cards) { c in at[c.todo.title].map { now.addingTimeInterval($0) } }.map(\.todo.title), ["new", "ask", "old", "never"])
  }

  func testArchiveGrouped() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let noon = Date(timeIntervalSince1970: 20_833 * 86400 + 43200)
    let cards = [card("a", .done, project: "life"), card("b", .done), card("c", .done, project: "life"), card("d", .done)]
    // b and c today, a yesterday, d undated.
    let at = ["a": -86400.0, "b": -60, "c": -120]
    let when = { (c: TodoBoardCard) in at[c.todo.title].map { noon.addingTimeInterval($0) } }
    let titles = { (g: [[TodoBoardCard]]) in g.map { $0.map(\.todo.title) } }
    XCTAssertEqual(titles(Mate.grouped(cards, by: .none, calendar: cal, project: \.project, when: when)), [["b", "c", "a", "d"]])
    XCTAssertEqual(titles(Mate.grouped(cards, by: .mate, calendar: cal, project: \.project, when: when)), [["b", "d"], ["c", "a"]])
    XCTAssertEqual(titles(Mate.grouped(cards, by: .day, calendar: cal, project: \.project, when: when)), [["b", "c"], ["a"], ["d"]])
    XCTAssertEqual(Mate.grouped([TodoBoardCard](), by: .none, project: \.project, when: when).count, 0)
  }

  /// ADR-0045: the sidebar's one list shows a conversation once, whoever holds it.
  func testOneListHoldsEachConversationOnce() {
    func with(_ c: TodoBoardCard, session: String?, pane: Int?) -> TodoBoardCard {
      var t = c.todo; t.session = session; t.mate = true
      return TodoBoardCard(todo: t, project: c.project, pane: pane, state: c.state)
    }
    func agent(_ pane: Int, _ session: String?) -> AgentSession {
      var s = AgentSession(chat: "clair", pane: pane, title: "Claude Code", cwd: "/w/clair", status: .running, activity: nil, detail: nil)
      s.sessionID = session
      return s
    }
    func chat(_ session: String, _ words: String) -> AgentHistory {
      AgentHistory(id: "Claude Code:" + session, provider: .claude, title: words, date: .now,
                   messages: [.init(id: session, role: "user", text: words, date: .now)], estimatedUSD: nil)
    }
    let cards = [with(card("a", .running, project: "clair"), session: "s-a", pane: 1), with(card("b", .done, project: "clair"), session: "s-b", pane: nil)]
    // Pane 1 is a's own agent; pane 2 has b's conversation resumed in a terminal; 3 and 4 are the owner's.
    let mine = Mate.byHand([agent(1, nil), agent(2, "s-b"), agent(3, "s-c"), agent(4, nil)], cards: cards)
    XCTAssertEqual(mine.map(\.pane), [3, 4])
    let chats = [chat("s-a", "依頼 a"), chat("s-c", "開いている"), chat("s-d", "昔の話"), chat("s-d", "昔の話"), chat("s-e", Mate.summaryPrompt("依頼 a"))]
    XCTAssertEqual(Mate.past(chats, cards: cards, agents: mine).map(\.sessionID), ["s-d"])
  }

  /// 「後で見る」 holds a request until something happens in it, or the owner takes it back.
  func testAside() {
    let at = Date(timeIntervalSince1970: 1_800_000_000.5)
    func with(_ state: TodoBoardCard.State, _ set: (inout ClairTodo) -> Void = { _ in }) -> TodoBoardCard {
      var t = card("a", state).todo
      t.later = at.formatted(ClairTodo.laterFormat); set(&t)
      return TodoBoardCard(todo: ClairTodo.parse(path: t.path, text: t.render(onto: "")), project: "clair", pane: nil, state: state)
    }
    for state in [TodoBoardCard.State.done, .blocked, .failed, .unreported, .idle] {
      XCTAssertEqual(Mate.aside(with(state), moved: nil), at)
      XCTAssertEqual(Mate.aside(with(state), moved: at - 0.2), at, "said just before")
      XCTAssertNil(Mate.aside(with(state), moved: at + 1), "said since")
    }
    XCTAssertNil(Mate.aside(with(.running), moved: nil))
    XCTAssertNil(Mate.aside(with(.done) { $0.archived = true }, moved: nil))
    XCTAssertNil(Mate.aside(with(.done) { $0.later = "false" }, moved: nil), "taken back")
    XCTAssertNil(Mate.aside(card("a", .done), moved: nil))
    let report = { (d: Date) in ISO8601DateFormatter().string(from: d) }
    XCTAssertEqual(Mate.aside(with(.done) { $0.doneAt = report(at - 60) }, moved: nil), at)
    XCTAssertNil(Mate.aside(with(.done) { $0.doneAt = report(at + 60) }, moved: nil), "reported since")
  }

  func testStep() {
    let o = ["a", "b", "c", "d"]
    XCTAssertEqual(Mate.step(o, from: "b", by: -1), "a")
    XCTAssertEqual(Mate.step(o, from: "b", by: 1), "c")
    XCTAssertNil(Mate.step(o, from: "a", by: -1))
    XCTAssertNil(Mate.step(o, from: "d", by: 1))
    XCTAssertEqual(Mate.step(o, from: nil, by: -1), "d")
    XCTAssertEqual(Mate.step(o, from: "gone", by: 1), "a")
    XCTAssertEqual(Mate.step(o, from: "a", by: 1, where: { $0 == "d" }), "d")
    XCTAssertNil(Mate.step(o, from: "c", by: 1, where: { $0 == "a" }))
    XCTAssertNil(Mate.step([], from: nil, by: 1))
  }

  func testTotalsAndPicks() {
    let t = Mate.totals([card("a", .running), card("b", .running), card("c", .blocked), card("d", .failed, project: "life")])
    XCTAssertEqual(t["clair"]?.working, 2)
    XCTAssertEqual(t["clair"]?.waiting, 1)
    XCTAssertEqual(t["life"]?.waiting, 1)
    XCTAssertEqual(Mate.picks(projects: ["life", "clair", "house"], open: "clair", query: ""), ["clair", "life", "house"])
    XCTAssertEqual(Mate.picks(projects: ["life", "clair", "house"], open: "clair", query: "ho"), ["house"])
    XCTAssertEqual(Mate.picks(projects: ["life", "clair", "house"], open: nil, query: "sag"), ["clair"])  // by the Mate's name too
    XCTAssertEqual(Mate.picks(projects: ["life"], open: "gone", query: ""), ["life"])
  }

  func testPickingWithoutAt() {
    let all = ["life", "clair", "sage60", "@work"]
    func pick(_ t: String) -> [String]? { Mate.picking(t, projects: all, open: "clair")?.picks }
    XCTAssertEqual(pick("cl"), ["clair"])
    XCTAssertEqual(pick("Work"), ["@work"])  // a specialist, without its `@`
    XCTAssertEqual(pick("sage"), ["clair", "sage60"])  // Sage is clair's Mate
    XCTAssertEqual(pick("sage 直して"), ["clair"])
    XCTAssertEqual(Mate.picking("clair 直して", projects: all, open: nil)?.word, "clair")
    XCTAssertNil(pick("")); XCTAssertNil(pick("air")); XCTAssertNil(pick("cl 直して")); XCTAssertNil(pick("予定を見る"))
    XCTAssertEqual(pick("@air"), ["clair"])
    XCTAssertEqual(pick("@nobody"), [])
  }

  func testFilter() {
    let cards = [card("タブを並べ替え", .done), card("日報", .done, project: "life"), card("タブ列の幅", .running, project: "life")]
    func titles(_ p: String?, _ q: String) -> [String] { Mate.filter(cards, project: p, query: q).map(\.todo.title) }
    XCTAssertEqual(titles("life", ""), ["日報", "タブ列の幅"])
    XCTAssertEqual(titles(nil, "タブ"), ["タブを並べ替え", "タブ列の幅"])
    XCTAssertEqual(titles(nil, "life タブ"), ["タブ列の幅"])  // Project name and title together
    XCTAssertEqual(titles(nil, "sage"), ["タブを並べ替え"])  // the Mate's name: clair's Sage
    XCTAssertEqual(titles("clair", "日報"), [])
  }

  func testSearchReadsNotesAndStopsWhenCancelled() async throws {
    let note = FileManager.default.temporaryDirectory.appending(path: "mate-search-\(UUID().uuidString).md")
    try "調べたこと".write(to: note, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: note) }
    func c(_ name: String, archived: Bool = false, artifacts: [String] = []) -> TodoBoardCard {
      var t = ClairTodo(path: "/t/\(name).md", title: name); t.mate = true; t.archived = archived
      return TodoBoardCard(todo: t, project: "clair", pane: nil, state: .done, artifacts: artifacts)
    }
    let cards = [c("a", archived: true, artifacts: [note.path]), c("b")]
    let chats = ["調べたこと", "ほか"].map { AgentHistory(id: "Claude Code:\($0)", provider: .claude, title: $0, date: .now, messages: [], estimatedUSD: nil) }
    let found = await Mate.search(cards, chats: chats, query: "調べた")
    XCTAssertEqual(found?.cards, ["/t/a.md"])
    XCTAssertEqual(found?.chats.map(\.title), ["調べたこと"])
    let stopped = await Task { withUnsafeCurrentTask { $0?.cancel() }; return await Mate.search(cards, chats: chats, query: "調べた") }.value
    XCTAssertNil(stopped)
  }

  func testVisibleAndKeys() {
    func c(_ name: String, mate: Bool, archived: Bool = false) -> TodoBoardCard {
      var t = ClairTodo(path: "/t/\(name).md", title: name); t.mate = mate; t.archived = archived
      return TodoBoardCard(todo: t, project: "clair", pane: nil, state: .done)
    }
    let cards = [c("todo", mate: false), c("req", mate: true), c("put away", mate: true, archived: true)]
    XCTAssertEqual(Mate.visible(cards, query: "").map(\.todo.title), ["req"])  // a plain TODO is never a Mate's
    XCTAssertEqual(Mate.visible(cards, query: " ").map(\.todo.title), ["req"])
    XCTAssertEqual(Mate.visible(cards, query: "put").map(\.todo.title), ["req", "put away"])  // a search finds archived ones
    // The keys survive a save; a plain TODO's file gets neither.
    var t = ClairTodo(path: "/t/a.md", title: "a"); t.mate = true; t.archived = true
    let text = t.render(onto: "")
    XCTAssertTrue(text.contains("mate: true\narchived: true"))
    let back = ClairTodo.parse(path: t.path, text: text)
    XCTAssertTrue(back.mate && back.archived)
    XCTAssertFalse(ClairTodo(path: "/t/b.md", title: "b").render(onto: "").contains("mate"))
  }

  func testTitle() {
    XCTAssertEqual(Mate.title("直して\n詳しくは…"), "直して")
    XCTAssertEqual(Mate.title("- **幅**を直して\n- 色も"), "幅を直して")
    XCTAssertEqual(Mate.title("-5 度で止まる"), "-5 度で止まる")
    XCTAssertEqual(Mate.title(String(repeating: "あ", count: 70)).count, 60)
  }

  func testArtifactsAreTheFilesTheAgentLeft() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    for f in ["ask.json", "image-1.png", "mock.html", "research.md", "shot.png", "query.sql", ".DS_Store", "decisions.md"] {
      try Data().write(to: dir.appending(path: f))
    }
    try FileManager.default.createDirectory(at: dir.appending(path: "sub"), withIntermediateDirectories: true)
    let outside = dir.appending(path: "../\(UUID().uuidString).html").standardizedFileURL.path
    try Data().write(to: URL(fileURLWithPath: outside))
    defer { try? FileManager.default.removeItem(atPath: outside) }
    let got = TodoBoardCard.artifacts(folder: dir.path, output: outside).map { ($0 as NSString).lastPathComponent }
    XCTAssertEqual(got, ["research.md", "decisions.md", "mock.html", "query.sql", "shot.png", (outside as NSString).lastPathComponent])
    XCTAssertEqual(TodoBoardCard.artifacts(folder: dir.path, output: "テスト 3 件通過").count, 5)
  }

  func testThreadShowsEachRoundsOwnFiles() {
    func f(_ name: String, _ at: TimeInterval) -> (path: String, at: Date) { ("/c/" + name, Date(timeIntervalSince1970: at)) }
    let all = Mate.made([f("plan.md", 40), f("a.png", 1), f("b.html", 2), f("notes.md", 3), f("list.sh", 4), f("map3.png", 20), f("map3.drawio", 21),
                         f("map4.drawio", 25), f("map4.png", 25), f("report.md", 30), f("report.png", 30)])
    // A picture and its source are one, the picture first; a note beside a picture of its name is its own.
    XCTAssertEqual(all.first { $0.name == "map4" }?.paths, ["/c/map4.png", "/c/map4.drawio"])
    XCTAssertEqual(all.map(\.name), ["plan.md", "report.md", "report.png", "map4", "map3", "list.sh", "notes.md", "b.html", "a.png"])

    let replies = [Date(timeIntervalSince1970: 10), Date(timeIntervalSince1970: 28)]
    func round(_ n: Int) -> [Mate.Made] { all.filter { Mate.round($0.at, replies: replies) == n } }
    // More than three and none named: the latest only.
    XCTAssertEqual(Mate.shown(round(0), all: all, words: "調べました").main.map(\.name), ["list.sh"])
    XCTAssertEqual(Mate.shown(round(0), all: all, words: "調べました").rest.count, 3)
    // An older version folds away.
    XCTAssertEqual(Mate.shown(round(1), all: all, words: "").main.map(\.name), ["map4"])
    XCTAssertEqual(Mate.shown(round(1), all: all, words: "").rest.map(\.name), ["map3"])
    // A named file is shown, also from another round; the end of a longer name is not it.
    XCTAssertEqual(Mate.shown(round(1), all: all, words: "図はmap3.pngを見て").main.map(\.name), ["map3"])
    XCTAssertEqual(Mate.shown(round(1), all: all, words: "`plan.md` に手順").main.map(\.name), ["plan.md"])
    XCTAssertFalse(Mate.mentions("whole-plan.md", file: "plan.md"))
    XCTAssertTrue(Mate.mentions("whole-plan.md と docs/plan.md", file: "plan.md"))
  }

  func testOnlyTheReportsOwnTwinIsHidden() {
    func say(_ role: String, _ text: String) -> AgentHistory.ChatItem { .message(.init(id: UUID().uuidString, role: role, text: text, date: .now)) }
    let first = [say("assistant", "結果: 図を描いた"), say("user", "手順も")]
    // The last round's report has no lines in the pane: the first round's stays.
    XCTAssertNil(Mate.twin(first + [say("assistant", "書いています")], at: 3))
    // The Mate reports, then says it in its pane: just after the split. What it reports to a later reply is another one.
    XCTAssertEqual(Mate.twin(first + [say("assistant", "結果: 手順を書いた")], at: 2), 2)
    XCTAssertEqual(Mate.twin(first + [say("assistant", "結果: 手順を書いた"), say("user", "もう少し"), say("assistant", "結果: 足した")], at: 2), 2)
  }

  func testThreadRows() {
    func msg(_ role: String, _ text: String) -> AgentHistory.Message { .init(id: text, role: role, text: text, date: .now) }
    func say(_ text: String) -> AgentHistory.ChatItem { .message(msg("assistant", text)) }
    func you(_ text: String) -> AgentHistory.ChatItem { .message(msg("user", text)) }
    func work(_ text: String) -> AgentHistory.ChatItem { .progress([msg("tool", text)]) }
    let log = [work("w1"), say("調べた"), you("図も"), work("w2"), say("結果: 描いた"), you("手順も"), work("w3")]

    // Working: the last steps and files go to the live row; each round before ends with its files.
    var r = Mate.rows(log, status: nil, reported: false, running: true)
    XCTAssertEqual(r.above.map(\.id), ["調べた", "図も", "結果: 描いた", "手順も"])
    XCTAssertEqual(r.above.map(\.head), [true, true, true, true])
    XCTAssertEqual(r.above.map(\.files), [0, nil, 1, nil])
    XCTAssertEqual(r.above.map { $0.work.map(\.text) }, [["w1"], [], ["w2"], []])
    XCTAssertEqual(r.work.map(\.text), ["w3"])
    XCTAssertEqual(r.round, 2)

    // Reported, its lines said in the pane just after: said once, with its round's steps; the round before keeps its report.
    r = Mate.rows(log + [say("結果: 書いた"), you("ありがとう"), say("はい")], status: 7, reported: true, running: false)
    XCTAssertEqual(r.above.map(\.id), ["調べた", "図も", "結果: 描いた", "手順も"])
    XCTAssertEqual(r.below.map(\.id), ["ありがとう", "はい"])
    XCTAssertEqual(r.below.map(\.files), [nil, 3])
    XCTAssertEqual(r.work.map(\.text), ["w3"])
    XCTAssertEqual(r.round, 2)

    // Stopped mid-turn with no report: the steps stand on their own.
    r = Mate.rows([work("w1"), you("続けて")], status: nil, reported: false, running: false)
    XCTAssertEqual(r.above.map { $0.work.count }, [1, 0])
  }

  /// What is said around the question sheet stays on the sheet (owner, 2026-12-24).
  func testThreadHidesTheQuestionSheet() {
    func msg(_ role: String, _ text: String) -> AgentHistory.Message { .init(id: text, role: role, text: text, date: .now) }
    func say(_ text: String) -> AgentHistory.ChatItem { .message(msg("assistant", text)) }
    func you(_ text: String) -> AgentHistory.ChatItem { .message(msg("user", text)) }
    func work(_ text: String) -> AgentHistory.ChatItem { .progress([msg("tool", text)]) }
    let answer = "[判断シートの回答] 1. 進めますか？ → 進める (記録: /c/decisions.md)"
    let log = [say("調べた"), you("図も"),
               .progress([msg("tool", "Read\tb.swift"), msg("tool", "Bash\tclair ask post card=/c.md questions='{}'")]), say("2 問聞きました"),
               you(answer), say("残りを待ちます"), you("[判断シートの相談] b「色」: 青は？ — 返事は clair ask reply"),
               work("Bash\tclair ask reply card=/c.md question=b text=x"), say("答えました")]

    // Waiting on the sheet: only the owner's own words and the Mate's others; the rest is folded into the work.
    var r = Mate.rows(log, status: nil, reported: false, running: false, asking: true)
    XCTAssertEqual(r.above.compactMap(\.message?.text), ["調べた", "図も"])
    XCTAssertEqual(r.above.map { $0.work.last?.text }, [nil, nil, "2 問聞きました"])

    // Answered: what it does next shows, in the round after the answer, and nothing said in between is lost.
    r = Mate.rows(log + [you(answer), work("Edit\ta.swift"), say("直した")], status: nil, reported: false, running: false)
    XCTAssertEqual(r.above.compactMap(\.message?.text), ["調べた", "図も", "直した"])
    XCTAssertEqual(r.above.last?.files, 4)
    XCTAssertEqual(r.above.last?.work.filter { $0.role != "tool" }.map(\.text), ["残りを待ちます", "答えました"])

    // Asked right after its own words, with none after: the words keep the round's files, and the asking has no row.
    r = Mate.rows([say("案です"), work("Bash\tclair ask post card=/c.md")], status: nil, reported: false, running: false, asking: true)
    XCTAssertEqual(r.above.map(\.id), ["案です"])
    XCTAssertEqual(r.above.map(\.files), [0])

    // An answer that went out with the owner's own words leaves those.
    XCTAssertEqual(Mate.said(answer + "\nあと README も"), "あと README も")
    XCTAssertEqual(Mate.said("判断シートを見直して"), "判断シートを見直して")
  }

  func testSkills() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "mate-skills-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    func put(_ dir: String, _ text: String) throws {
      let d = root.appending(path: dir)
      try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
      try text.write(to: d.appending(path: "SKILL.md"), atomically: true, encoding: .utf8)
    }
    try put(".claude/skills/task", "---\nname: clair-task\ndescription: Implement a change\n---\n# body")
    try put(".agents/skills/task", "---\nname: clair-task\ndescription: the other copy\n---\n")
    try put(".agents/skills/release", "---\nname: \"release\"\ndescription: >\n  Cut a\n  version\nother: x\n---\n")
    try put(".agents/skills/bare", "no front matter")
    try put("home/.claude/skills/mine", "---\nname: mine\ndescription: user skill\n---\n")
    try put("home/.claude/skills/task", "---\nname: clair-task\ndescription: user copy\n---\n")
    let skills = Mate.skills(root: root.path, home: root.appending(path: "home").path)
    XCTAssertEqual(skills, [.init(name: "bare", description: ""), .init(name: "clair-task", description: "Implement a change"),
                            .init(name: "mine", description: "user skill"), .init(name: "release", description: "Cut a version")])
    XCTAssertEqual(Mate.skills(root: "/nonexistent", home: "/nonexistent"), [])

    XCTAssertEqual(Mate.skillQuery("/"), "")
    XCTAssertEqual(Mate.skillQuery("直して /cl"), "cl")
    XCTAssertEqual(Mate.skillQuery("直して\n/re"), "re")
    XCTAssertNil(Mate.skillQuery("直して"))
    XCTAssertNil(Mate.skillQuery("/Users/daiki"))
    XCTAssertNil(Mate.skillQuery("/task "))
    XCTAssertEqual(Mate.skillPicks(skills, query: "ver").map(\.name), ["release"])
    XCTAssertEqual(Mate.skillPicks(skills, query: "a").map(\.name), ["bare", "clair-task", "release"])
    XCTAssertEqual(Mate.insertSkill("clair-task", into: "直して /cl"), "直して /clair-task ")
  }

  func testReply() {
    let text = "結果: shuho スキルを追加した\n確認: `clair schedule list` で確認\n\n成果物: commit c00e99a\n未了: なし\n"
    XCTAssertEqual(Mate.reply(text), Mate.Reply(note: "shuho スキルを追加した", checked: "`clair schedule list` で確認", output: "commit c00e99a", pending: "なし"))
    XCTAssertEqual(Mate.reply("- **結果**：できた")?.note, "できた")
    // Anything else in the message keeps it as plain words; so does a report with no 結果.
    XCTAssertNil(Mate.reply("終わりました。\n結果: できた"))
    XCTAssertNil(Mate.reply("確認: テスト"))
    XCTAssertNil(Mate.reply("ふつうの返事"))
  }

  func testReportText() {
    XCTAssertEqual(Mate.reportText(note: "できた", rows: [("確認", "テスト"), ("成果物", nil), ("残り", "なし")]), "できた\n確認: テスト")
    XCTAssertEqual(Mate.reportText(note: nil, rows: [("残り", "iPad")]), "残り: iPad")
  }

  func testLink() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "mate-link-\(UUID().uuidString)").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: dir.appending(path: "docs"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appending(path: "docs/a.md").path
    FileManager.default.createFile(atPath: file, contents: Data())
    func link(_ s: String) -> Mate.Link? { Mate.link(URL(string: s)!, folder: dir.path) }
    XCTAssertEqual(link("https://github.com/o/r/pull/3"), .web(URL(string: "https://github.com/o/r/pull/3")!))
    XCTAssertEqual(link("mailto:a@b.c"), .web(URL(string: "mailto:a@b.c")!))
    // A path relative to the Mate's folder, absolute, or a file URL; the line from `#L` or `:N`.
    XCTAssertEqual(link("docs/a.md"), .file(path: file, line: nil))
    XCTAssertEqual(link("docs/a.md#L12-L20"), .file(path: file, line: 12))
    XCTAssertEqual(link("docs/a.md:7:3"), .file(path: file, line: 7))
    XCTAssertEqual(link(file + ":9"), .file(path: file, line: 9))
    XCTAssertEqual(link(URL(fileURLWithPath: file).absoluteString + "#L4"), .file(path: file, line: 4))
    XCTAssertEqual(Mate.link(URL(string: "a.md:2")!, folder: dir.path + "/docs"), .file(path: file, line: 2))
    // Missing files, folders and other schemes go nowhere.
    XCTAssertNil(link("docs/missing.md"))
    XCTAssertNil(link("docs"))
    XCTAssertNil(link("slack://open"))
  }

  func testSentWordsAreFollowedUntilRead() throws {
    let at = ISO8601DateFormatter().date(from: "2026-12-22T10:00:00Z")!
    let file = URL.temporaryDirectory.appending(path: "clair-sent-\(UUID().uuidString).jsonl")
    defer { try? FileManager.default.removeItem(at: file) }
    func read(_ text: String, _ rows: String...) throws -> Bool {
      try rows.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
      return AgentHistoryReader.prompts(file: file, since: at).contains(where: Mate.Sent(text: text, at: at).isIn)
    }
    func user(_ text: String, _ time: String = "10:00:01") -> String {
      #"{"type":"user","timestamp":"2026-12-22T\#(time).000Z","message":{"content":"\#(text)"}}"#
    }
    XCTAssertTrue(try read("直して\nください", user("直して ください")))
    XCTAssertTrue(try read("直して", #"{"type":"attachment","timestamp":"2026-12-22T10:00:01.000Z","attachment":{"type":"queued_command","prompt":"直して"}}"#), "read mid-turn")
    XCTAssertTrue(try read("/deploy now", user("<command-name>/deploy</command-name>")))
    XCTAssertFalse(try read("直して", user("直して", "09:59:59")), "the same words, sent earlier")
    XCTAssertFalse(try read("直して", #"{"type":"queue-operation","operation":"enqueue","timestamp":"2026-12-22T10:00:01.000Z","content":"直して"}"#), "queued, not read")
    XCTAssertFalse(try read("/deploy", user("[Request interrupted by user]"), user("<task-notification>x</task-notification>")))

    var words = [Mate.Sent(text: "a", at: at)]
    XCTAssertEqual(Mate.relay([], gone: true), .wait)
    XCTAssertEqual(Mate.relay(words, gone: false), .type)
    XCTAssertEqual(Mate.relay(words, gone: true), .callBack)
    words[0].typed = true
    XCTAssertEqual(Mate.relay(words, gone: false), .wait)
    XCTAssertEqual(Mate.relay(words, gone: true), .callBack, "its terminal ended before it read them")
    words[0].recalled = true
    XCTAssertEqual(Mate.relay(words, gone: true), .giveUp)
    XCTAssertEqual(Mate.relay(words + [Mate.Sent(text: "b", at: at)], gone: true), .callBack)
  }

  func testBashWords() {
    XCTAssertEqual(Mate.bash("!git status"), "git status")
    XCTAssertEqual(Mate.bash("！ ls\npwd"), "ls\npwd", "typed with a Japanese IME")
    for words in ["!", "！ ", "![図](a.png)", "直して!", ""] { XCTAssertNil(Mate.bash(words), words) }

    func sent(_ text: String, typed: Bool = false) -> Mate.Sent { var s = Mate.Sent(text: text, at: .now); s.typed = typed; return s }
    XCTAssertTrue(sent("！ls").isIn(AgentHistoryReader.formatUserText("<bash-input>ls</bash-input>")!))
    XCTAssertFalse(sent("!ls").isIn("数えて。!ls"), "reached the model as words")

    let a = sent("a"), b = sent("b"), ls = sent("!ls"), pwd = sent("!pwd")
    XCTAssertEqual(Mate.next([a, ls, b], idle: true), [a, b], "a command is never pasted with other words")
    XCTAssertEqual(Mate.next([ls, pwd], idle: true), [ls])
    XCTAssertEqual(Mate.next([ls], idle: false), [])
    XCTAssertEqual(Mate.next([sent("!ls", typed: true), pwd], idle: true), [], "one at a time")
  }

  func testTailFillsAColumnFromTheFoot() {
    let rows = (0..<20).map { Mate.Row(id: "\($0)", message: .init(id: "\($0)", role: "assistant", text: $0 == 18 ? String(repeating: "長い行\n", count: 40) : "短い", date: .now), owner: false, head: true) }
    XCTAssertEqual(Mate.tail(rows, height: 100).map(\.id), ["18", "19"], "a long message fills it alone")
    XCTAssertEqual(Mate.tail(Array(rows[..<18]), height: 100).map(\.id), ["16", "17"])
    XCTAssertEqual(Mate.tail(rows, height: 0).count, 0)
    XCTAssertEqual(Mate.tail(rows, height: .infinity).count, 20)
    XCTAssertEqual(Mate.tail(rows, height: 1e6).count, 20)
  }

  func testSummaryTitle() {
    XCTAssertEqual(Mate.summaryTitle("\n「Mate 依頼の題を要約に」\n"), "Mate 依頼の題を要約に")
    XCTAssertNil(Mate.summaryTitle("  \n"))
    XCTAssertNil(Mate.summaryTitle(String(repeating: "あ", count: 61)))
    XCTAssertTrue(Mate.summaryPrompt("x").hasSuffix("<依頼>\nx\n</依頼>"))
  }
}
