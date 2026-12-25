import Foundation

/// How an open thread is cut into rounds — the owner's request or reply and what the Mate did with it — and which of the
/// files in the card's folder each round shows (owner, 2026-12-22: every file the Mate ever made stood under its last words).
extension Mate {
  /// Something the Mate made: one file, or a picture with the source it was exported from (`plan.png` + `plan.drawio`).
  public struct Made: Equatable, Sendable, Identifiable {
    /// The one to show first.
    public let paths: [String]
    /// When any of them was last written.
    public let at: Date
    public var id: String { paths[0] }
    public var isPicture: Bool { Mate.isPicture(paths[0]) }
    public var name: String {
      let file = paths[0] as NSString
      return paths.count > 1 ? (file.lastPathComponent as NSString).deletingPathExtension : file.lastPathComponent
    }
    /// The name without a trailing version number: `whole-plan3` and `whole-plan7` are versions of one thing.
    /// ponytail: numbered but unrelated files (`shot1`, `shot2`) fold too; they stay one click away.
    var series: String {
      let stem = ((paths[0] as NSString).lastPathComponent as NSString).deletingPathExtension
      return stem.replacing(/[-_ ]?v?\d+$/, with: "")
    }
  }

  static func isPicture(_ path: String) -> Bool {
    ["png", "jpg", "jpeg", "gif", "webp", "svg"].contains((path as NSString).pathExtension.lowercased())
  }

  /// The card's files, newest first. A picture takes in the files of its own name, except notes and pages, which are read
  /// on their own.
  public static func made(_ files: [(path: String, at: Date)]) -> [Made] {
    var order: [String] = [], groups: [String: [(path: String, at: Date)]] = [:]
    let pictures = Set(files.map(\.path).filter(isPicture).map { ($0 as NSString).deletingPathExtension })
    for f in files {
      let stem = (f.path as NSString).deletingPathExtension, ext = (f.path as NSString).pathExtension.lowercased()
      let key = pictures.contains(stem) && !["md", "html", "htm"].contains(ext) ? stem : f.path
      if groups[key] == nil { order.append(key) }
      groups[key, default: []].append(f)
    }
    return order.map { key in
      let g = groups[key]!
      return Made(paths: g.map(\.path).filter(isPicture) + g.map(\.path).filter { !isPicture($0) }, at: g.map(\.at).max()!)
    }.sorted { ($0.at, $1.id) > ($1.at, $0.id) }
  }

  /// What a round shows and what it folds away. Shown: the files its words name, whenever they were made (3 at most);
  /// with none named, the round's own when they are 3 or fewer, else its latest. An older version of a file never counts.
  public static func shown(_ round: [Made], all: [Made], words: String) -> (main: [Made], rest: [Made]) {
    let named = all.filter { m in m.paths.contains { mentions(words, file: ($0 as NSString).lastPathComponent) } }
    var series: Set<String> = []
    let latest = round.filter { series.insert($0.series).inserted }
    let main = !named.isEmpty ? Array(named.prefix(3)) : latest.count <= 3 ? latest : Array(latest.prefix(1))
    return (main, round.filter { !main.contains($0) })
  }

  /// `words` name `file`: the whole name, not the end of a longer one (`plan.md` in `whole-plan.md`).
  static func mentions(_ words: String, file: String) -> Bool {
    func joins(_ c: Character) -> Bool { c.isASCII && (c.isLetter || c.isNumber || c == "-" || c == "_") }
    var from = words.startIndex
    while let r = words.range(of: file, range: from..<words.endIndex) {
      if r.lowerBound == words.startIndex || !joins(words[words.index(before: r.lowerBound)]),
        r.upperBound == words.endIndex || !joins(words[r.upperBound]) { return true }
      from = r.upperBound
    }
    return false
  }

  /// When the owner wrote each reply: round 0 is the request, round n the n-th of these.
  public static func replies(_ log: [AgentHistory.ChatItem]) -> [Date] {
    log.compactMap { fromOwner($0) ? $0.anchor.date : nil }
  }

  /// The round a moment falls in.
  public static func round(_ at: Date, replies: [Date]) -> Int { replies.lastIndex { $0 <= at }.map { $0 + 1 } ?? 0 }

  /// The four-line report the Mate wrote in its pane beside the `todo update` that made the card's own report, which says
  /// the same: the last one of the round the card's report (at `split`) belongs to. An earlier round's stays in the thread.
  public static func twin(_ log: [AgentHistory.ChatItem], at split: Int) -> Int? {
    let from = log[..<split].lastIndex(where: fromOwner).map { $0 + 1 } ?? 0
    let to = log[split...].firstIndex(where: fromOwner) ?? log.count
    return log[from..<to].lastIndex { if case .message(let m) = $0 { reply(m.text) != nil } else { false } }
  }

  public static func fromOwner(_ item: AgentHistory.ChatItem) -> Bool {
    if case .message(let m) = item { m.role == "user" } else { false }
  }

  /// The owner's words without the lines Clair typed for an answered, consulted or returned question; empty when that is
  /// all there is. The question sheet tells those, so the thread does not (owner, 2026-12-24).
  static func said(_ text: String) -> String {
    let tags = [DecisionSheet.answerTag, DecisionSheet.consultTag, DecisionSheet.returnTag]
    guard tags.contains(where: text.contains) else { return text }
    return text.split(separator: "\n", omittingEmptySubsequences: false).filter { line in !tags.contains { line.hasPrefix($0) } }
      .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// The steps end by putting a question on the sheet or replying there, so the words after them only say so.
  /// ponytail: reads the step's one recorded line; an `ask post` on a later line of a script is missed and its words show.
  static func asked(_ item: AgentHistory.ChatItem) -> Bool {
    if case .progress(let steps) = item { steps.last { $0.role == "tool" }.map(asks) ?? false } else { false }
  }

  private static func onlyAsks(_ steps: [AgentHistory.Message]) -> Bool {
    let tools = steps.filter { $0.role == "tool" }
    return !tools.isEmpty && tools.allSatisfy(asks)
  }
  private static func asks(_ tool: AgentHistory.Message) -> Bool {
    ["clair ask post", "clair ask reply", "clair ask_post", "clair ask_reply"].contains(where: tool.text.contains)
  }

  /// One message of the thread: the words (nil: only the work or the files), the steps that led to them, and the round
  /// whose files close it.
  public struct Row: Identifiable, Sendable {
    public let id: String
    public let message: AgentHistory.Message?
    public let owner: Bool
    /// The first of its sender's run: it carries the face and the name.
    public let head: Bool
    public var work: [AgentHistory.Message] = []
    public var files: Int?
  }

  /// The thread's messages around the card's report or question.
  public struct Rows: Sendable {
    public var above: [Row] = [], below: [Row] = []
    /// The steps told beside the report or question, or on the live row while the Mate works.
    public var work: [AgentHistory.Message] = []
    /// The report's or question's round; with neither, the latest. Its files stand with the report, the question or the live row.
    public var round = 0
  }

  /// About how tall words stand in a thread, on the low side: enough to say which of the last messages fill a column.
  public static func height(_ text: String) -> Double {
    30 + text.split(whereSeparator: \.isNewline).reduce(0) { $0 + Double(1 + $1.utf16.count / 60) * 22 }
  }
  public static func height(_ rows: [Row]) -> Double { rows.reduce(0) { $0 + height($1.message?.text ?? "") } }
  public static func height(_ log: [AgentHistory.ChatItem]) -> Double {
    log.reduce(0) { sum, item in if case .message(let m) = item { sum + height(m.text) } else { sum + height("") } }
  }

  /// The last rows that stand at least `height` tall together, all of them if they do not.
  public static func tail(_ rows: [Row], height: Double) -> [Row] {
    guard height < .infinity else { return rows }
    var i = rows.count, left = height
    while i > 0, left > 0 { i -= 1; left -= Self.height(rows[i].message?.text ?? "") }
    return Array(rows[i...])
  }

  /// `status` is where the report or question sits in the log (nil: none), `reported` that it is a report, `running` that
  /// the Mate works now, `asking` that its question sheet waits on the owner. Steps go beside the words they led to instead of a row
  /// of their own (owner, 2026-12-22).
  public static func rows(_ log: [AgentHistory.ChatItem], status: Int?, reported: Bool, running: Bool, asking: Bool = false) -> Rows {
    var out = Rows(), round = 0, work: [AgentHistory.Message] = []
    let hidden = reported ? status.flatMap { twin(log, at: $0) } : nil
    out.round = status.map { log[..<$0].count(where: fromOwner) } ?? log.count(where: fromOwner)
    // The owner's line that was only about the sheet.
    func sheet(_ i: Int) -> Bool {
      guard log.indices.contains(i), fromOwner(log[i]), case .message(let m) = log[i] else { return false }
      return said(m.text).isEmpty
    }
    func mates(_ i: Int) -> Bool { log.indices.contains(i) && !fromOwner(log[i]) }
    for i in log.indices {
      let below = status.map { i >= $0 } ?? false
      // Who spoke just before: the request opens the thread, and the report is the Mate's.
      let previous = (below ? out.below : out.above).last?.owner ?? !below
      func add(_ r: Row) { if below { out.below.append(r) } else { out.above.append(r) } }
      if case .message(let m) = log[i], fromOwner(log[i]) {
        round += 1
        // Still a round of its own, so the files made after an answer stay under what the Mate said after it.
        if !sheet(i) { add(Row(id: m.id, message: .init(id: m.id, role: m.role, text: said(m.text), date: m.date), owner: true, head: !previous)) }
        continue
      }
      // Between two answers, or an answer and the next question, with nothing done: 「残りを待ちます」. Kept with the next steps.
      if case .message(let m) = log[i], sheet(i - 1), sheet(i + 1) || (asking && i == log.count - 1) { work.append(m); continue }
      let mine = status != nil && round == out.round
      switch log[i] {
      case .message(let m):
        if i > 0, i != hidden, asked(log[i - 1]) {
          work.append(m)
          // Nothing but asking: no row at all, kept with the next steps.
          if onlyAsks(work) { continue }
          if mine || (running && i == log.count - 1) { out.work += work }
          else { add(Row(id: m.id, message: nil, owner: false, head: previous, work: work)) }
          work = []
        } else if i != hidden { add(Row(id: m.id, message: m, owner: false, head: previous, work: work)); work = [] }
      case .progress(let steps):
        if mates(i + 1), i + 1 != hidden { work += steps }
        else if mine || (running && i == log.count - 1) { out.work += work + steps; work = [] }
        else if onlyAsks(steps) {
          work += steps
          if !mates(i - 1) { continue }  // else the words before it are this round's last, and its files go under them
        }
        else { add(Row(id: log[i].id, message: nil, owner: false, head: previous, work: work + steps)); work = [] }
      }
      if !mates(i + 1), !mine, !(running && round == out.round) {
        if let last = below ? out.below.last : out.above.last, !last.owner {
          if below { out.below[out.below.count - 1].files = round } else { out.above[out.above.count - 1].files = round }
        } else { add(Row(id: "files:\(round)", message: nil, owner: false, head: true, files: round)) }
      }
    }
    return out
  }
}
