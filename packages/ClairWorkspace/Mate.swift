import Foundation

/// ADR-0044: a Project's Mate — the name and face over the cards (requests) of that Project. Not a process: each request
/// runs its own session, so a Mate can be working on several at once.
public enum Mate {
  /// A Mate's name: a short English name picked from the Project name's hash (owner, 2026-12-15), so it never changes for a
  /// Project; "clair" → "Sage". Two Projects can share a name, so the Project is shown beside it and `@` matches either.
  /// A card with no Project belongs to a plain "Mate".
  public static func name(_ project: String?) -> String {
    guard let p = project, !p.isEmpty, p != ClairTodo.noProject else { return "Mate" }
    return names[Int(hash(p) % UInt32(names.count))]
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

  /// The list's tabs: あなた宛て (waiting on the owner, then today's finished ones), 完了 (finished, then still going), すべて.
  public enum Tab: String, CaseIterable, Sendable { case forYou, done, all }

  /// One titled run of rows in a tab ("" = no heading).
  public struct Section: Equatable, Sendable {
    public var title: String
    public var cards: [TodoBoardCard]
  }

  /// What the Mate screen lists (owner, 2026-12-15): only requests made to a Mate (`mate: true`), never the TODO list;
  /// an archived one comes back only to a search.
  public static func visible(_ cards: [TodoBoardCard], query: String) -> [TodoBoardCard] {
    let searching = !query.allSatisfy(\.isWhitespace)
    return cards.filter { $0.todo.mate && (searching || !$0.todo.archived) }
  }

  /// The card needs the owner: a question, a stop, or an exit without a report.
  public static func needsYou(_ c: TodoBoardCard) -> Bool { c.state == .blocked || c.state == .failed || c.state == .unreported }

  /// A tab's sections. `cards` is the board's order; finished ones go newest first.
  public static func sections(_ tab: Tab, cards: [TodoBoardCard], archived: [TodoBoardCard] = [], now: Date = .now,
                              calendar: Calendar = .current) -> [Section] {
    let done = (cards + archived).filter { $0.state == .done }.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    let today = done.filter { $0.doneAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false }
    let sections: [Section]
    switch tab {
    case .forYou:
      sections = [Section(title: "", cards: cards.filter(needsYou)), Section(title: "今日の完了", cards: today)]
    case .done:
      sections = [Section(title: "", cards: today), Section(title: "もっと前", cards: done.filter { c in !today.contains { $0.todo.path == c.todo.path } }),
                  Section(title: "進めています", cards: cards.filter { $0.state == .running })]
    case .all:
      sections = [Section(title: "", cards: cards.filter { $0.state != .done } + done)]
    }
    return sections.filter { !$0.cards.isEmpty }
  }

  /// The Mate screen's narrowing: one Mate's Project, then every word of `query` in the request (title, body, the card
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

  /// A request's card title: its first line, cut at 60 characters; the whole text stays in the card's body.
  public static func title(_ request: String) -> String {
    let line = request.split(separator: "\n").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
    return line.count > 60 ? String(line.prefix(59)) + "…" : line
  }
}
