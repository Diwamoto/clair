import Foundation

/// ADR-0044: a Project's Mate — the name and face over the cards (requests) of that Project. Not a process: each request
/// runs its own session, so a Mate can be working on several at once.
public enum Mate {
  /// A Mate's name: a short English name picked from the Project name's hash (owner, 2026-12-15), so it never changes for a
  /// Project; "clair" → "Sage". Two Projects can share a name, so the Project is shown beside it and `@` matches either.
  /// A card with no Project belongs to a plain "Mate".
  public static func name(_ project: String?) -> String {
    guard let p = project, !p.isEmpty, p != ClairTodo.noProject else { return "Mate" }
    if p.hasPrefix(Specialist.prefix) { return String(p.dropFirst()) }
    return names[Int(hash(p) % UInt32(names.count))]
  }

  /// A specialist Mate (owner, 2026-12-17): not a Project's, but one skill's — the owner writes
  /// `~/.clair/specialists/<name>.md` with `skill:` and optionally `dir:` (where it works, default `~/Projects`) in its
  /// front matter. Its requests carry `@<name>` where a Project's carry the Project's name, so every Mate list, face,
  /// search and thread takes it as one more Mate; `todo.run` starts it in `dir` on its skill.
  /// ponytail: a Project folder named `@…` would read as a specialist; give specialists their own card key if one appears.
  public struct Specialist: Equatable, Sendable {
    public static let prefix = "@"
    public let name: String
    public let skill: String
    public let dir: String
    /// The key its requests carry in `project`.
    public var key: String { Self.prefix + name }

    public static func folder(home: URL = .homeDirectory) -> URL { home.appending(path: ".clair/specialists") }

    /// Every specialist the owner wrote, by name; a file without `skill:` is not one.
    public static func all(home: URL = .homeDirectory) -> [Specialist] {
      let files = (try? FileManager.default.contentsOfDirectory(atPath: folder(home: home).path)) ?? []
      return files.filter { $0.hasSuffix(".md") }.sorted().compactMap { load(String($0.dropLast(3)), home: home) }
    }

    /// The specialist a request's `project` names, if it names one.
    public static func of(_ project: String?, home: URL = .homeDirectory) -> Specialist? {
      guard let p = project, p.hasPrefix(prefix) else { return nil }
      return load(String(p.dropFirst()), home: home)
    }

    static func load(_ name: String, home: URL) -> Specialist? {
      guard !name.isEmpty, !name.contains("/"),
            let text = try? String(contentsOf: folder(home: home).appending(path: name + ".md"), encoding: .utf8) else { return nil }
      let meta = frontMatter(text)
      guard let skill = meta["skill"].map({ $0.hasPrefix("/") ? String($0.dropFirst()) : $0 }), !skill.isEmpty else { return nil }
      let dir = meta["dir"].flatMap { $0.isEmpty ? nil : ($0 as NSString).expandingTildeInPath }
      return Specialist(name: name, skill: skill, dir: dir ?? WorkbenchState.workdir)
    }
  }

  static let names = ["Pip", "Juno", "Milo", "Nova", "Otto", "Remy", "Sage", "Tess", "Wren", "Ziggy",
                      "Bea", "Cass", "Dot", "Fig", "Hugo", "Ivy", "Kit", "Lumi", "Moss", "Nell"]

  /// FNV-1a 32-bit over the UTF-16 units, as the design system's `nameHash` does, so a face matches the canvas.
  public static func hash(_ s: String) -> UInt32 {
    var n: UInt32 = 2166136261
    for c in s.utf16 { n ^= UInt32(c); n = n &* 16777619 }
    return n
  }

  /// The open eyes' shape from the Project name: 0 round, 1 tall, 2 wide.
  public static func eyeShape(_ project: String) -> Int { Int(hash(project) % 3) }

  /// The colour a Mate wears when its Project has no group colour.
  public static func fallbackColor(_ project: String) -> String { ["blue", "green", "amber", "red", "purple"][Int(hash(project) % 5)] }

  /// A Mate's face state for a card: the eyes say it.
  public enum Face: String, Sendable { case idle, work, ask, done, fail }

  public static func face(_ s: TodoBoardCard.State) -> Face {
    switch s {
    case .idle: .idle
    case .running: .work
    case .blocked: .ask
    case .done: .done
    case .failed, .unreported: .fail
    }
  }

  /// What the Mate list holds (owner, 2026-12-15): only requests made to a Mate (`mate: true`), never the TODO list;
  /// an archived one comes back only to a search.
  public static func visible(_ cards: [TodoBoardCard], query: String) -> [TodoBoardCard] {
    let searching = !query.allSatisfy(\.isWhitespace)
    return cards.filter { $0.todo.mate && (searching || !$0.todo.archived) }
  }

  /// The card needs the owner: a question, a stop, or an exit without a report. One put away, finished or not, does not.
  public static func needsYou(_ c: TodoBoardCard) -> Bool { !c.todo.archived && (c.state == .blocked || c.state == .failed || c.state == .unreported) }

  /// Since when the owner has the request put aside (「後で見る」, owner 2026-12-22), nil when it is in the list. It comes back
  /// by itself once something happens in it: it works again, it reports, or `moved` — when either side last spoke or the
  /// Mate last asked — is later than that.
  public static func aside(_ c: TodoBoardCard, moved: Date?) -> Date? {
    guard !c.todo.archived, c.state != .running, let at = c.todo.laterAt else { return nil }
    let reported = c.todo.doneAt.flatMap { try? Date($0, strategy: .iso8601) }
    return [moved, reported].compactMap { $0 }.contains { $0 > at } ? nil : at
  }

  /// What the owner has seen of each thread, as this Mac keeps it: one "<card path>\t<replies when last open>" per line.
  /// A bare path (kept before the count was, or opened before its count was read) is read up to now.
  public static func seen(_ list: String) -> [String: Int?] {
    var out: [String: Int?] = [:]
    for line in list.split(separator: "\n") {
      let p = line.split(separator: "\t", maxSplits: 1)
      out[String(p[0])] = p.count > 1 ? Int(p[1]) : Int?.none
    }
    return out
  }

  /// Slack's unread thread (owner, 2026-12-17): the Mate said something since the owner last had it open, or it
  /// finished and was never opened. Archived ones and ones that wait on the owner (framed already) are not.
  public static func unread(_ c: TodoBoardCard, replies: Int, seen: [String: Int?]) -> Bool {
    guard !c.todo.archived, !needsYou(c) else { return false }
    switch seen[c.todo.path] {
    case nil: return c.state == .done || replies > 0
    case .some(nil): return false
    case .some(let n?): return replies > n
    }
  }

  /// The latest activity first: the Mate list (owner 2026-12-18), one list with no sections, each row's state told by its
  /// colour and icon.
  public static func recent(_ cards: [TodoBoardCard], when: (TodoBoardCard) -> Date?) -> [TodoBoardCard] {
    cards.map { ($0, when($0) ?? .distantPast) }.sorted { $0.1 > $1.1 }.map(\.0)
  }

  /// How 過去 groups its rows (owner 2026-12-22): not at all, by Mate (Project), or by day.
  public enum ArchiveGrouping: String, CaseIterable, Sendable { case none, mate, day }

  /// Rows that have a Project and a date (`Entry`) in groups, each the latest first, the group holding the latest row first:
  /// by Project, or by the calendar day of `when` (no date: one group at the foot). `.none` is one group. `when` is asked
  /// once per row: it reads files.
  public static func grouped<T>(_ items: [T], by g: ArchiveGrouping, calendar: Calendar = .current,
                                project: (T) -> String?, when: (T) -> Date?) -> [[T]] {
    let sorted = items.map { ($0, when($0)) }.sorted { $0.1 ?? .distantPast > $1.1 ?? .distantPast }
    guard g != .none else { return sorted.isEmpty ? [] : [sorted.map(\.0)] }
    var order: [String] = [], groups: [String: [T]] = [:]
    for (item, at) in sorted {
      let k = g == .mate ? project(item) ?? "" : at.map { "\(calendar.startOfDay(for: $0).timeIntervalSinceReferenceDate)" } ?? ""
      if groups[k] == nil { order.append(k) }
      groups[k, default: []].append(item)
    }
    return order.map { groups[$0]! }
  }

  /// ADR-0045: one row of the sidebar's one list — a request, an agent started by hand, or a past chat.
  public enum Entry: Identifiable, Sendable {
    case request(TodoBoardCard), agent(AgentSession), chat(AgentHistory)
    public var id: String {
      switch self { case .request(let c): c.todo.path; case .agent(let s): s.id; case .chat(let h): h.id }
    }
  }

  /// The agents started by hand: a request's own agent is that request's row.
  public static func byHand(_ agents: [AgentSession], cards: [TodoBoardCard]) -> [AgentSession] {
    let mine = cards.filter(\.todo.mate)
    let panes = Set(mine.compactMap { c in c.pane.flatMap { pane in c.project.map { NotificationLog.paneKey($0, pane) } } })
    let sessions = Set(mine.compactMap(\.todo.session))
    return agents.filter { !panes.contains($0.id) && !($0.sessionID.map(sessions.contains) ?? false) }
  }

  /// The past chats that are rows of their own: not a request's conversation, not one an agent has open now, each
  /// conversation once, and not the `claude -p` runs that only made a request's title.
  public static func past(_ chats: [AgentHistory], cards: [TodoBoardCard], agents: [AgentSession]) -> [AgentHistory] {
    var taken = Set(cards.filter(\.todo.mate).compactMap(\.todo.session) + agents.compactMap(\.sessionID))
    return chats.filter { $0.messages.first?.text.hasPrefix(summaryAsk) != true && taken.insert($0.sessionID).inserted }
  }

  /// The Mate list's narrowing: one Mate's Project, then every word of `query` in the request (title, body, the card
  /// folder's notes, note, branch, PR) or in the Mate's name or Project name.
  public static func filter(_ cards: [TodoBoardCard], project: String?, query: String) -> [TodoBoardCard] {
    let mine = project.map { p in cards.filter { $0.project == p } } ?? cards
    let words = query.lowercased().split(whereSeparator: \.isWhitespace)
    guard !words.isEmpty else { return mine }
    return mine.filter { c in
      let who = "\(c.project ?? "") \(name(c.project))".lowercased()
      let rest = words.filter { !who.contains($0) }
      return rest.isEmpty || !TodoBoardCard.search([c], rest.joined(separator: " ")).isEmpty
    }
  }

  /// What the sidebar's search found for `query`: the requests, by card path, and the past chats.
  public struct Found: Sendable {
    public let query: String
    public let cards: Set<String>
    public let chats: [AgentHistory]
  }

  /// The sidebar's search over the requests, archived ones too, and the past chats. Never on the main thread: it reads
  /// every card folder's notes. nil once cancelled, so a word typed meanwhile does not wait for this one.
  @concurrent public static func search(_ cards: [TodoBoardCard], chats: [AgentHistory], query: String) async -> Found? {
    var paths: Set<String> = [], hits: [AgentHistory] = []
    for c in visible(cards, query: query) {
      if Task.isCancelled { return nil }
      if !filter([c], project: nil, query: query).isEmpty { paths.insert(c.todo.path) }
    }
    let words = SearchText.words(query)
    for h in chats {
      if Task.isCancelled { return nil }
      if h.matches(words) { hits.append(h) }
    }
    return Found(query: query, cards: paths, chats: hits)
  }

  /// Slack's ⌥↑ / ⌥↓ over the list (top to bottom): the next path from `from` by `step` (±1) that is `wanted`, no wrap.
  /// With nothing open, ⌥↑ starts from the foot (the latest) and ⌥↓ from the top. nil when there is none that way.
  public static func step(_ order: [String], from: String?, by step: Int, where wanted: (String) -> Bool = { _ in true }) -> String? {
    let i = from.flatMap(order.firstIndex(of:)) ?? (step < 0 ? order.count : -1)
    return stride(from: i + step, to: step < 0 ? -1 : order.count, by: step).lazy.map { order[$0] }.first(where: wanted)
  }

  /// Slack's 「N 件の返信」 under a request: the words said in its thread after the request (`messages` is the session's
  /// transcript, whose first item is the card's opening; progress rows are not messages), plus the Mate's report or
  /// question when it has one (`status`).
  public static func replies(_ messages: [AgentHistory.Message], status: Bool) -> Int {
    AgentHistory.chatItems(messages).dropFirst().filter { if case .message = $0 { true } else { false } }.count + (status ? 1 : 0)
  }

  /// When the owner last wrote in the thread after the request (`messages` as for `replies`): a thread the owner just
  /// wrote in goes to the top of the list, as in Slack (owner 2026-12-21).
  public static func lastSaid(_ messages: [AgentHistory.Message]) -> Date? {
    AgentHistory.chatItems(messages).dropFirst().last { if case .message(let m) = $0 { m.role == "user" } else { false } }?.anchor.date
  }

  /// Per Project: how many of its requests are working and how many wait on the owner (the Mate list's 「作業中 1 · あなた待ち 2」).
  public static func totals(_ cards: [TodoBoardCard]) -> [String: (working: Int, waiting: Int)] {
    var out: [String: (working: Int, waiting: Int)] = [:]
    for c in cards {
      let k = c.project ?? ""
      var t = out[k] ?? (0, 0)
      if c.state == .running { t.working += 1 }
      if needsYou(c) { t.waiting += 1 }
      out[k] = t
    }
    return out
  }

  /// The ⌘⇧I bar's `@` list: the open Project's Mate first, then the rest most recent first, narrowed by what follows `@`.
  public static func picks(projects: [String], open: String?, query: String) -> [String] {
    let q = query.lowercased()
    let ordered = (open.map { o in projects.contains(o) ? [o] : [] } ?? []) + projects.filter { $0 != open }
    return q.isEmpty ? ordered : ordered.filter { $0.lowercased().contains(q) || name($0).lowercased().contains(q) }
  }

  /// The Mate being picked at the start of a ⌘⇧I request: its first word (with any `@`) and the Mates it matches; nil when
  /// the words are only a request. `@` is not needed (owner, 2026-12-24): a bare word picks by the start of a Mate's or
  /// Project's name, and once a space follows only by the whole name, so "I need…" does not offer Ivy.
  public static func picking(_ text: String, projects: [String], open: String?) -> (word: String, picks: [String])? {
    let word = String(text.prefix { !$0.isWhitespace })
    if word.hasPrefix("@") { return (word, picks(projects: projects, open: open, query: String(word.dropFirst()))) }
    guard !word.isEmpty else { return nil }
    let w = word.lowercased(), whole = word.count < text.count
    let found = picks(projects: projects, open: open, query: word).filter { p in
      let project = p.hasPrefix(Specialist.prefix) ? String(p.dropFirst()) : p
      return [project, name(p)].map { $0.lowercased() }.contains { whole ? $0 == w : $0.hasPrefix(w) }
    }
    return found.isEmpty ? nil : (word, found)
  }

  /// A skill in the Project's repository, suggested after `/` in a request (owner, 2026-12-16).
  public struct Skill: Hashable, Sendable {
    public let name: String
    public let description: String
  }

  /// The skills a Mate can use: the repository's `<root>/.claude/skills/*/SKILL.md` and `.agents/skills`, then the
  /// user's own under `home` (`~/.claude/skills`, `~/.agents/skills`; owner, 2026-12-16), by the front matter's `name`
  /// (else the folder) and `description`, once per name (the repository's wins), sorted.
  public static func skills(root: String, home: String = NSHomeDirectory()) -> [Skill] {
    var seen: [String: Skill] = [:]
    for base in [root, home].flatMap({ r in [".claude/skills", ".agents/skills"].map { URL(fileURLWithPath: r).appending(path: $0) } }) {
      for folder in (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? [] {
        guard let text = try? String(contentsOf: base.appending(path: folder).appending(path: "SKILL.md"), encoding: .utf8) else { continue }
        let meta = frontMatter(text)
        let name = meta["name"] ?? folder
        if seen[name] == nil { seen[name] = Skill(name: name, description: meta["description"] ?? "") }
      }
    }
    return seen.values.sorted { $0.name < $1.name }
  }

  /// `key: value` lines of a SKILL.md's front matter; a `>` / `|` value takes the indented lines under it, joined.
  static func frontMatter(_ text: String) -> [String: String] {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return [:] }
    var out: [String: String] = [:]
    var key: String?
    for line in lines.dropFirst() {
      if line.trimmingCharacters(in: .whitespaces) == "---" { break }
      if line.first?.isWhitespace == true, let k = key {
        out[k] = [out[k] ?? "", line.trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty }.joined(separator: " ")
        continue
      }
      guard let colon = line.firstIndex(of: ":") else { key = nil; continue }
      let k = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
      var v = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
      if [">", "|", ">-", "|-"].contains(v) { v = "" }
      if v.count >= 2, let q = v.first, q == "\"" || q == "'", v.last == q { v = String(v.dropFirst().dropLast()) }
      out[k] = v
      key = k
    }
    return out
  }

  /// The word being typed after a `/` at the end of a request (start of the text or after a space or line break), for the skill list.
  public static func skillQuery(_ text: String) -> String? { lastWord(text, after: "/") }

  private static func lastWord(_ text: String, after mark: Character) -> String? {
    let word = text.split(omittingEmptySubsequences: false, whereSeparator: \.isWhitespace).last.map(String.init) ?? ""
    guard word.first == mark, !word.dropFirst().contains(mark) else { return nil }
    return String(word.dropFirst())
  }

  /// The skills whose name (or else description) holds what follows `/`; names first, at most 8.
  public static func skillPicks(_ skills: [Skill], query: String) -> [Skill] {
    let q = query.lowercased()
    guard !q.isEmpty else { return Array(skills.prefix(8)) }
    let byName = skills.filter { $0.name.lowercased().contains(q) }
    return Array((byName + skills.filter { !byName.contains($0) && $0.description.lowercased().contains(q) }).prefix(8))
  }

  /// The request with the `/` word being typed replaced by the chosen skill.
  public static func insertSkill(_ name: String, into text: String) -> String {
    guard let q = skillQuery(text) else { return text }
    return String(text.dropLast(q.count + 1)) + "/\(name) "
  }

  /// The harness's four-line report (結果 / 確認 / 成果物 / 未了) a Mate also writes in its pane, so the thread can set it as
  /// the report card's rows. nil unless every non-blank line is one of the four (a leading `- ` and `**` are tolerated)
  /// and 結果 is there.
  public struct Reply: Equatable, Sendable {
    public var note = "", checked: String?, output: String?, pending: String?
  }

  public static func reply(_ text: String) -> Reply? {
    var r = Reply(), found = false
    for raw in text.split(separator: "\n") {
      var line = raw.trimmingCharacters(in: .whitespaces)
      if line.isEmpty { continue }
      if line.hasPrefix("- ") { line.removeFirst(2) }
      line = line.replacing("**", with: "")
      guard let colon = line.firstIndex(where: { $0 == ":" || $0 == "：" }) else { return nil }
      let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
      switch line[..<colon].trimmingCharacters(in: .whitespaces) {
      case "結果": r.note = value; found = true
      case "確認": r.checked = value
      case "成果物": r.output = value
      case "未了": r.pending = value
      default: return nil
      }
    }
    return found ? r : nil
  }

  /// The report card as text, for copying: what came of it, then a line for each row the card has (「なし」 is left out, as there).
  public static func reportText(note: String?, rows: [(label: String, value: String?)]) -> String {
    ([note] + rows.map { r in r.value.flatMap { $0 == "なし" ? nil : r.label + ": " + $0 } }).compactMap { $0 }.joined(separator: "\n")
  }

  /// Where a link in a Mate's words goes: a web page (http / https / mailto, in the default browser) or a file it points
  /// at (opened in Clair at its line). A relative path is the Mate's working `folder`'s; `#L12` or a trailing `:12` is
  /// the line. nil for anything else (other schemes, a file that is not there): the click does nothing.
  public enum Link: Equatable, Sendable { case web(URL), file(path: String, line: Int?) }

  public static func link(_ url: URL, folder: String) -> Link? {
    let scheme = url.scheme?.lowercased()
    if let scheme, ["http", "https", "mailto"].contains(scheme) { return .web(url) }
    // `Foo.swift:12` parses as scheme `foo.swift`, so any other scheme is tried as a path too.
    var raw = scheme == "file" ? url.path : (url.absoluteString.removingPercentEncoding ?? url.absoluteString)
    var line: Int?
    if let hash = raw.firstIndex(of: "#") {
      let fragment = raw[raw.index(after: hash)...]
      if fragment.hasPrefix("L") { line = Int(fragment.dropFirst().prefix { $0.isNumber }) }
      raw = String(raw[..<hash])
    }
    if scheme == "file", let f = url.fragment, f.hasPrefix("L") { line = Int(f.dropFirst().prefix { $0.isNumber }) }
    if let m = raw.firstMatch(of: /:(\d+)(?::\d+)?$/) {
      line = line ?? Int(m.1)
      raw = String(raw[..<m.range.lowerBound])
    }
    let path = (raw as NSString).expandingTildeInPath
    guard !path.isEmpty, let file = WorkbenchProject.normalizedFile(path.hasPrefix("/") ? path : URL(fileURLWithPath: folder).appending(path: path).path)
    else { return nil }
    return .file(path: file, line: line)
  }

  /// The owner's words sent into a thread. Typed into a terminal is not delivered: a Claude Code that ends first takes them
  /// with it, so they are followed until its transcript has them (owner, 2026-12-22).
  public struct Sent: Equatable, Sendable {
    public let text: String
    public let at: Date
    /// A terminal took them.
    public var typed = false
    /// They went with a conversation called back, and are in the card's body.
    public var recalled = false
    /// The transcript has them.
    public var read = false
    public init(text: String, at: Date) { self.text = text; self.at = at }

    /// A prompt the transcript recorded after `at` carries these words. By their start, whitespace aside: Claude Code may join
    /// them to others or set them differently. It records a `/skill` in another form, so there any prompt counts; a `!command`
    /// counts only as one bash mode ran (`AgentHistoryReader.formatUserText`), not as words that reached the model.
    public func isIn(_ prompt: String) -> Bool {
      if text.hasPrefix("/") { return true }
      let words = Mate.bash(text).map { "```bash\n$ " + $0 } ?? text
      return prompt.filter { !$0.isWhitespace }.contains(words.filter { !$0.isWhitespace }.prefix(48))
    }
  }

  /// The command of words meant for Claude Code's bash mode (`!git status`), nil for any other words. A Japanese IME types
  /// the `!` full-width. `![` opens a Markdown picture.
  public static func bash(_ text: String) -> String? {
    guard let first = text.first, "!！".contains(first), !text.hasPrefix("![") else { return nil }
    let command = text.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
    return command.isEmpty ? nil : command
  }

  /// Which of a thread's unread words to type now. Plain ones go together and at once. A `!command` goes alone, and only when
  /// Claude Code is `idle`: pasted with other words they would run too, stopping the turn for it (Esc) can put the stopped
  /// prompt back in front of it, and its Return could answer a permission dialog that opened meanwhile.
  public static func next(_ unread: [Sent], idle: Bool) -> [Sent] {
    let new = unread.filter { !$0.typed }, plain = new.filter { bash($0.text) == nil }
    if !plain.isEmpty { return plain }
    return idle && !unread.contains(where: \.typed) ? Array(new.prefix(1)) : []
  }

  /// What to do next with a thread's unread words. `gone`: no shell of the thread's agent runs.
  public enum Relay: Equatable, Sendable { case wait, type, callBack, giveUp }
  public static func relay(_ unread: [Sent], gone: Bool) -> Relay {
    if unread.isEmpty { return .wait }
    // Once each: a Mate that ends every time it is called back must not be started forever.
    if gone { return unread.contains { !$0.recalled } ? .callBack : .giveUp }
    return unread.contains { !$0.typed } ? .type : .wait
  }

  /// A request's card title: its first line without its list, quote and bold marks, cut at 60 characters; the whole text
  /// stays in the card's body.
  public static func title(_ request: String) -> String {
    let line = (request.split(separator: "\n").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? "")
      .replacing(/^(?:[-*+>]|\d{1,9}[.)]|#{1,6})\s+/, with: "").replacing("**", with: "").replacing("~~", with: "")
    return line.count > 60 ? String(line.prefix(59)) + "…" : line
  }

  /// How that question opens, by which `past` knows its runs.
  static let summaryAsk = "次の依頼に、Claude のチャットのタイトルのような"

  /// What `claude -p` is asked for a request's summary title, like a Claude chat's (owner, 2026-12-17). The body goes
  /// in on stdin, never on the shell line.
  public static func summaryPrompt(_ request: String) -> String {
    "\(summaryAsk) 20 字ほどの要約の題を付けてください。依頼の言語で、体言止め、引用符・句点・前置きなし、題の 1 行だけを出力してください。\n\n<依頼>\n\(request.prefix(4000))\n</依頼>"
  }

  /// The title in `claude -p`'s answer: its first non-empty line without quotes, or nil when there is none or it is too long to be one.
  public static func summaryTitle(_ output: String) -> String? {
    let line = output.split(separator: "\n").lazy.map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\"'「」『』#*"))) }
      .first { !$0.isEmpty }
    guard let line, line.count <= 60 else { return nil }
    return line
  }
}
