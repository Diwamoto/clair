import Foundation

/// ADR-0030 / ADR-0041: an agent's questions to the owner about one card (`ask.post`), answered one at a time in a
/// floating panel (`ask.answer`), talked over (`ask.consult` / `ask.reply`) or sent back (`ask.return`). Kept next to the
/// card as `<card>/ask.json`, so a restart or an hours-long wait loses nothing; each answer also goes to
/// `<card>/decisions.md` and into the asking agent's pane.
public struct DecisionSheet: Codable, Equatable, Sendable {
  public struct Option: Codable, Equatable, Sendable {
    public var id: String
    public var label: String
    public var detail: String?
    /// A file in the card's folder, previewed inside the option. Absolute after validation.
    public var html: String?
  }

  public struct Question: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case single, multi, text }
    /// ADR-0041: whose turn the question is. open / replied: the owner's; waiting (a consult) / returned: the agent's;
    /// answered / delegated (「任せる」): settled.
    public enum Status: String, Codable, Sendable { case open, waiting, replied, returned, answered, delegated }
    public struct Message: Codable, Equatable, Sendable {
      public var owner: Bool
      public var text: String
    }
    public var id: String
    public var kind: Kind
    /// What to decide, in one sentence.
    public var prompt: String
    /// Why it is asked now.
    public var context: String?
    /// What the choice changes.
    public var impact: String?
    public var options: [Option]?
    /// Option id(s) selected when the sheet opens.
    public var recommended: [String]?
    /// Why the recommended option.
    public var reason: String?
    /// The question's own material — code, a screen, a diagram — as a file in the card's folder, shown large beside the
    /// question (owner, 2026-12-06). Absolute after validation.
    public var html: String?
    public var status: Status = .open
    /// The owner's consults and send-backs and the agent's replies, oldest first.
    public var thread: [Message] = []

    public var settled: Bool { status == .answered || status == .delegated }
    /// The owner has something to do on it.
    public var owed: Bool { status == .open || status == .replied }

    // `recommended` may come as one id or a list.
    enum CodingKeys: String, CodingKey { case id, kind, prompt, context, impact, options, recommended, reason, html, status, thread }
    public init(from d: Decoder) throws {
      let c = try d.container(keyedBy: CodingKeys.self)
      id = try c.decode(String.self, forKey: .id)
      kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .single
      prompt = try c.decode(String.self, forKey: .prompt)
      context = try c.decodeIfPresent(String.self, forKey: .context)
      impact = try c.decodeIfPresent(String.self, forKey: .impact)
      reason = try c.decodeIfPresent(String.self, forKey: .reason)
      html = try c.decodeIfPresent(String.self, forKey: .html)
      status = try c.decodeIfPresent(Status.self, forKey: .status) ?? .open
      thread = try c.decodeIfPresent([Message].self, forKey: .thread) ?? []
      options = try c.decodeIfPresent([Option].self, forKey: .options)
      if let list = try? c.decodeIfPresent([String].self, forKey: .recommended) { recommended = list }
      else { recommended = try c.decodeIfPresent(String.self, forKey: .recommended).map { [$0] } }
    }
  }

  /// dismissed: the owner set the sheet aside unanswered (見送る) — the asking chat is over, so no answer is sent.
  public enum State: String, Codable, Sendable { case pending, answered, dismissed }

  public var title: String?
  /// そもそも: what the work is, where it stands, and why this sheet is out — so a question still reads after hours away
  /// (owner, 2026-12-07). Shown above every question's explanation.
  public var background: String?
  public var questions: [Question]
  /// The terminal key of the agent that asked; the answers are typed into it.
  public var asker: String?
  public var state: State = .pending
  /// Question id → chosen option ids, or the typed text as one element.
  public var answers: [String: [String]] = [:]
  public var comment: String?
  /// Question id → the owner's free-text note beside a choice.
  public var notes: [String: String] = [:]

  enum CodingKeys: String, CodingKey { case title, background, questions, asker, state, answers, comment, notes }
  public init(from d: Decoder) throws {
    let c = try d.container(keyedBy: CodingKeys.self)
    title = try c.decodeIfPresent(String.self, forKey: .title)
    background = try c.decodeIfPresent(String.self, forKey: .background)
    questions = try c.decode([Question].self, forKey: .questions)
    asker = try c.decodeIfPresent(String.self, forKey: .asker)
    state = try c.decodeIfPresent(State.self, forKey: .state) ?? .pending
    answers = try c.decodeIfPresent([String: [String]].self, forKey: .answers) ?? [:]
    comment = try c.decodeIfPresent(String.self, forKey: .comment)
    notes = try c.decodeIfPresent([String: String].self, forKey: .notes) ?? [:]
  }

  public static let maxQuestions = 20

  /// The question the panel shows: the first one not settled and not sent back. A consulted question waits at the end.
  public var current: Question? { questions.first { !$0.settled && $0.status != .returned } }
  /// How many questions need the owner (the board's 「判断 N」).
  public var owed: Int { questions.filter(\.owed).count }

  /// Moves a question to the end of the queue: the panel takes questions in array order.
  mutating func toBack(_ id: String) {
    guard let i = questions.firstIndex(where: { $0.id == id }) else { return }
    questions.append(questions.remove(at: i))
  }

  /// `~/.clair/todo/<name>/` — where the card's research.md / plan.md live.
  public static func folder(card: String) -> String { (card as NSString).deletingPathExtension }
  static func file(card: String) -> String { folder(card: card) + "/ask.json" }

  public static func load(card: String) -> DecisionSheet? {
    (try? Data(contentsOf: URL(fileURLWithPath: file(card: card)))).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
  }

  public static func pending(card: String) -> Bool { load(card: card)?.state == .pending }

  func save(card: String) throws {
    try FileManager.default.createDirectory(atPath: Self.folder(card: card), withIntermediateDirectories: true)
    let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try enc.encode(self).write(to: URL(fileURLWithPath: Self.file(card: card)), options: .atomic)
  }

  /// Decodes an agent's sheet and checks it: unique ids, options where a choice is asked, recommendations that exist,
  /// and HTML previews that are files inside the card's folder.
  public static func validate(_ json: String, card: String) throws(CommandError) -> DecisionSheet {
    let sheet: DecisionSheet
    do { sheet = try JSONDecoder().decode(Self.self, from: Data(json.utf8)) } catch {
      throw CommandError(.invalidInput, #"questions must be JSON {"title":…,"background":…,"questions":[{"id":…,"kind":"single|multi|text","prompt":…,"context":…,"html":…,"options":[{"id":…,"label":…,"detail":…,"html":…}],"recommended":…}]}"#)
    }
    var s = sheet
    s.state = .pending; s.answers = [:]; s.comment = nil; s.notes = [:]; s.asker = nil
    for i in s.questions.indices { s.questions[i].status = .open; s.questions[i].thread = [] }
    guard !s.questions.isEmpty, s.questions.count <= maxQuestions else { throw CommandError(.invalidInput, "1 to \(maxQuestions) questions") }
    guard Set(s.questions.map(\.id)).count == s.questions.count else { throw CommandError(.invalidInput, "question ids must be unique") }
    // Symlinks resolved: the preview gets read access to this folder, so it must not lead elsewhere.
    let dir = URL(fileURLWithPath: folder(card: card)).standardizedFileURL.path
    func inFolder(_ html: String) throws(CommandError) -> String {
      let abs = URL(fileURLWithPath: html.hasPrefix("/") ? html : dir + "/" + html).standardizedFileURL.path
      let real = URL(fileURLWithPath: abs).resolvingSymlinksInPath().path
      let realDir = URL(fileURLWithPath: dir).resolvingSymlinksInPath().path
      let linked = (try? FileManager.default.destinationOfSymbolicLink(atPath: dir)) != nil
      guard abs.hasPrefix(dir + "/"), !linked, real.hasPrefix(realDir + "/"), FileManager.default.fileExists(atPath: abs) else {
        throw CommandError(.invalidInput, "\(html) is not a file in \(dir)")
      }
      return abs
    }
    for (qi, q) in s.questions.enumerated() {
      guard !q.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CommandError(.invalidInput, "question \(q.id) has no prompt") }
      if let html = q.html { s.questions[qi].html = try inFolder(html) }
      let options = q.options ?? []
      if q.kind == .text {
        guard options.isEmpty else { throw CommandError(.invalidInput, "text question \(q.id) takes no options") }
        continue
      }
      guard !options.isEmpty, Set(options.map(\.id)).count == options.count else {
        throw CommandError(.invalidInput, "question \(q.id) needs options with unique ids")
      }
      let rec = q.recommended ?? []
      guard rec.allSatisfy({ r in options.contains { $0.id == r } }), q.kind == .multi || rec.count <= 1 else {
        throw CommandError(.invalidInput, "question \(q.id): recommended must name its option(s)")
      }
      for (oi, o) in options.enumerated() {
        if let html = o.html { s.questions[qi].options![oi].html = try inFolder(html) }
      }
    }
    return s
  }

  /// Checks the owner's answers against the questions: every choice is an option, single takes at most one.
  public func checked(_ answers: [String: [String]]) throws(CommandError) -> [String: [String]] {
    var out: [String: [String]] = [:]
    for (id, values) in answers {
      guard let q = questions.first(where: { $0.id == id }) else { throw CommandError(.invalidInput, "no question \(id)") }
      switch q.kind {
      case .text:
        let text = values.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { out[id] = [text] }
      case .single, .multi:
        guard values.allSatisfy({ v in q.options?.contains { $0.id == v } == true }), q.kind == .multi || values.count <= 1 else {
          throw CommandError(.invalidInput, "question \(id): pick from its options")
        }
        if !values.isEmpty { out[id] = values }
      }
    }
    return out
  }

  /// Notes must name a question; blank ones are dropped.
  public func checked(notes: [String: String]) throws(CommandError) -> [String: String] {
    var out: [String: String] = [:]
    for (id, text) in notes {
      guard questions.contains(where: { $0.id == id }) else { throw CommandError(.invalidInput, "no question \(id)") }
      let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
      if !t.isEmpty { out[id] = t }
    }
    return out
  }

  /// The answers as Markdown: what goes to decisions.md and, flattened, into the agent's pane.
  public var summary: String { summary(of: nil) }

  /// The answers to `ids` (every question when nil), numbered as they stand in the sheet.
  public func summary(of ids: Set<String>?) -> String {
    var lines: [String] = []
    for (i, q) in questions.enumerated() where ids?.contains(q.id) ?? true {
      if q.status == .delegated { lines.append("\(i + 1). \(q.prompt) → 任せる(agent が決める)"); continue }
      let picked = answers[q.id] ?? []
      // No option picked but words written: the owner's own answer, none of the options (owner, 2026-12-21).
      if q.kind != .text, picked.isEmpty, let own = notes[q.id] { lines.append("\(i + 1). \(q.prompt) → 自分の答え: \(own)"); continue }
      let value = q.kind == .text
        ? (picked.first ?? "(回答なし — agent が決める)")
        : picked.isEmpty ? "(回答なし — agent が決める)" : picked.compactMap { p in q.options?.first { $0.id == p }?.label }.joined(separator: " / ")
      let note = notes[q.id].map { " — 補足: \($0)" } ?? ""
      lines.append("\(i + 1). \(q.prompt) → \(value)\(note)")
    }
    if ids == nil, let c = comment?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty { lines.append("コメント: \(c)") }
    return lines.joined(separator: "\n")
  }

  /// How each line Clair types into the asking agent's pane for the owner begins; a Mate's thread hides those lines (`Mate.said`).
  static let answerTag = "[判断シートの回答]", consultTag = "[判断シートの相談]", returnTag = "[判断シートの差し戻し]"

  /// One line for the asking agent's prompt (a newline would submit early).
  public func reply(card: String, of ids: Set<String>? = nil) -> String {
    "\(Self.answerTag) \(summary(of: ids).replacingOccurrences(of: "\n", with: " / ")) (記録: \(Self.folder(card: card))/decisions.md)"
  }

  /// One line for the agent; newlines in the owner's text would submit early.
  static func line(_ text: String) -> String { text.split(whereSeparator: \.isNewline).joined(separator: " ") }

  /// The question `id`, still open to the owner (not settled, not sent back).
  func live(_ id: String) throws(CommandError) -> Int {
    guard state == .pending, let i = questions.firstIndex(where: { $0.id == id }) else { throw CommandError(.preconditionFailed, "no open question \(id)") }
    guard !questions[i].settled, questions[i].status != .returned else { throw CommandError(.preconditionFailed, "question \(id) is not waiting for the owner") }
    return i
  }

  /// ADR-0041: the owner asks the agent about a question. It waits at the end of the queue for the reply.
  mutating func consult(_ id: String, text: String, card: String) throws(CommandError) -> String {
    let i = try live(id), t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !t.isEmpty else { throw CommandError(.invalidInput, "text is empty") }
    questions[i].thread.append(Question.Message(owner: true, text: t)); questions[i].status = .waiting
    let q = questions[i]; toBack(id)
    try store(card: card)
    return Self.line("\(Self.consultTag) \(id)「\(q.prompt)」: \(t) — 返事は clair ask reply card=\(card) question=\(id) text=\"<返事>\" --compact")
  }

  /// ADR-0041: the owner sends a question back with a reason; the agent rewrites it (`ask.reply … revised=`). 「任せる」
  /// (`delegate`) settles it instead: the agent decides.
  mutating func sendBack(_ id: String, reason: String, delegate: Bool, card: String, now: Date = .now) throws(CommandError) -> String {
    let i = try live(id), r = reason.trimmingCharacters(in: .whitespacesAndNewlines)
    guard delegate || !r.isEmpty else { throw CommandError(.invalidInput, "reason is empty") }
    questions[i].thread.append(Question.Message(owner: true, text: delegate ? "任せる" + (r.isEmpty ? "" : ": \(r)") : "突き返し: \(r)"))
    if delegate {
      questions[i].status = .delegated
      if !r.isEmpty { notes[id] = r }
      try settle([id], card: card, now: now)
      return reply(card: card, of: [id])
    }
    questions[i].status = .returned
    try store(card: card)
    return Self.line("\(Self.returnTag) \(id)「\(questions[i].prompt)」: \(r) — 書き直した問を clair ask reply card=\(card) question=\(id) text=\"<何を変えたか>\" revised='<この問の JSON>' --compact で出し直す")
  }

  /// ADR-0041: the agent answers a consult or a send-back. `revised` (one question's JSON) replaces the question, which
  /// goes back to the end of the queue for the owner.
  mutating func reply(_ id: String, text: String, revised: String?, card: String) throws(CommandError) {
    guard state == .pending, let i = questions.firstIndex(where: { $0.id == id }), !questions[i].settled else {
      throw CommandError(.preconditionFailed, "no open question \(id)")
    }
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !t.isEmpty else { throw CommandError(.invalidInput, "text is empty") }
    var q = questions[i]
    let was = q.status
    if let revised {
      guard let obj = try? JSONSerialization.jsonObject(with: Data(revised.utf8)) as? [String: Any] else {
        throw CommandError(.invalidInput, "revised must be one question's JSON")
      }
      var o = obj; o["id"] = id
      let one = String(decoding: (try? JSONSerialization.data(withJSONObject: ["questions": [o]])) ?? Data(), as: UTF8.self)
      let thread = q.thread
      q = try Self.validate(one, card: card).questions[0]
      q.thread = thread
      q.status = .open
    } else if q.status != .open {
      q.status = .replied
    }
    q.thread.append(Question.Message(owner: false, text: t))
    questions[i] = q
    if revised != nil || was == .returned { toBack(id) }  // a consulted question already waits at the end
    try store(card: card)
  }

  /// 見送る: the whole sheet stops waiting on the owner. Nothing reaches the agent or decisions.md — it is not a decision.
  mutating func dismiss(card: String) throws(CommandError) {
    guard state == .pending else { throw CommandError(.preconditionFailed, "the sheet is not waiting for the owner") }
    state = .dismissed
    try store(card: card)
  }

  /// nil (the whole sheet, with its comment) when `ids` names every question.
  static func whole(_ ids: Set<String>, of sheet: DecisionSheet) -> Set<String>? { ids == Set(sheet.questions.map(\.id)) ? nil : ids }

  private func store(card: String) throws(CommandError) {
    do { try save(card: card) } catch { throw CommandError(.preconditionFailed, error.localizedDescription) }
  }

  /// Records answers to some questions: the sheet, then a dated block appended to decisions.md. Every question named in
  /// `answers` or `notes` is settled; the sheet is answered once all are.
  mutating func answer(_ answers: [String: [String]], comment: String?, notes: [String: String] = [:], card: String,
                       now: Date = .now) throws(CommandError) {
    guard state == .pending else { throw CommandError(.preconditionFailed, "the sheet is already answered") }
    let ids = Set(answers.keys).union(notes.keys)
    guard !ids.isEmpty else { throw CommandError(.invalidInput, "answer at least one question") }
    for id in ids where questions.first(where: { $0.id == id })?.settled == true { throw CommandError(.preconditionFailed, "question \(id) is already answered") }
    self.answers.merge(try checked(answers)) { $1 }
    self.notes.merge(try checked(notes: notes)) { $1 }
    if let comment { self.comment = comment }
    for i in questions.indices where ids.contains(questions[i].id) { questions[i].status = .answered }
    try settle(ids, card: card, now: now)
  }

  private mutating func settle(_ ids: Set<String>, card: String, now: Date) throws(CommandError) {
    if questions.allSatisfy(\.settled) { state = .answered }
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
    let block = "## \(title ?? "判断") (\(f.string(from: now)))\n\n\(summary(of: Self.whole(ids, of: self)))\n\n"
    let path = Self.folder(card: card) + "/decisions.md"
    do {
      try save(card: card)
      if let h = FileHandle(forWritingAtPath: path) {
        defer { try? h.close() }
        try h.seekToEnd(); try h.write(contentsOf: Data(block.utf8))
      } else {
        try Data(("# 判断の記録\n\n" + block).utf8).write(to: URL(fileURLWithPath: path))
      }
    } catch { throw CommandError(.preconditionFailed, error.localizedDescription) }
  }
}
