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

  /// `status` is where the report or question sits in the log (nil: none), `reported` that it is a report, `running` that
  /// the Mate works now. Steps go beside the words they led to instead of a row of their own (owner, 2026-12-22).
  public static func rows(_ log: [AgentHistory.ChatItem], status: Int?, reported: Bool, running: Bool) -> Rows {
    var out = Rows(), round = 0, work: [AgentHistory.Message] = []
    let hidden = reported ? status.flatMap { twin(log, at: $0) } : nil
    out.round = status.map { log[..<$0].count(where: fromOwner) } ?? log.count(where: fromOwner)
    func mates(_ i: Int) -> Bool { log.indices.contains(i) && !fromOwner(log[i]) }
    for i in log.indices {
      let below = status.map { i >= $0 } ?? false
      // Who spoke just before: the request opens the thread, and the report is the Mate's.
      let previous = (below ? out.below : out.above).last?.owner ?? !below
      func add(_ r: Row) { if below { out.below.append(r) } else { out.above.append(r) } }
      if case .message(let m) = log[i], fromOwner(log[i]) {
        round += 1
        add(Row(id: m.id, message: m, owner: true, head: !previous))
        continue
      }
      let mine = status != nil && round == out.round
      switch log[i] {
      case .message(let m):
        if i != hidden { add(Row(id: m.id, message: m, owner: false, head: previous, work: work)); work = [] }
      case .progress(let steps):
        if mates(i + 1), i + 1 != hidden { work = steps }
        else if mine || (running && i == log.count - 1) { out.work += steps }
        else { add(Row(id: log[i].id, message: nil, owner: false, head: previous, work: steps)) }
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
