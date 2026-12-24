import Foundation

/// A Clair TODO: one Markdown file under `~/.clair/todo`, front matter + free-form context.
public struct ClairTodo: Equatable, Sendable {
  public var path: String
  public var title: String
  public var priority: Int
  public var due: String?
  public var done: Bool
  /// Front-matter keys Clair does not own (`kr:` …), as read; `render(onto:)` keeps them in the file.
  public var extra: [String: String] = [:]
  /// The card's keys (#82): its agent, where it runs and what the agent reported. Retired workflow keys (`stage`, `lane`,
  /// `retry`, `difficulty`) stay in `extra`, so an old card still loads and keeps them in its file.
  public var branch: String?
  public var pr: String?
  /// The terminal key (`root#pane`) of the card's agent.
  public var agent: String?
  /// A Project name, `none` (no Project) or, from older cards, a path.
  public var project: String?
  /// `ok` / `failed`: what the card's agent reported when it finished.
  public var result: String?
  public var note: String?
  /// When the agent reported its result (ISO 8601); the file's mtime stands in when absent.
  public var doneAt: String?
  /// The agent's provider session id (Claude Code's), so its conversation resumes after the pane is gone.
  public var session: String?
  /// ADR-0042: the rest of the agent's 4-line report (`note` is its 結果): how it checked, what it made, what is left.
  public var checked: String?
  public var output: String?
  public var pending: String?
  /// ADR-0042: what Clair last read of `pr` with `gh pr view`: passing / failing / pending / none / merged / closed.
  /// Written by Clair only, never by an agent.
  public var ci: String?
  /// ADR-0042: the worktree the card's agent works in, when it made one. Clair removes it once the PR merged or closed and
  /// nothing is left in it (`ClairPRStatus.sweep`); skill `clair-sweep` handles the rest.
  public var worktree: String?
  /// ADR-0044: the card is a request made to a Mate (⌘⇧I). The Mate list shows only these; a plain TODO is not a Mate's.
  public var mate = false
  /// The owner put the finished request away: the Mate list leaves it out unless a search finds it.
  public var archived = false
  /// 「後で見る」 (owner, 2026-12-22): when the owner put the request aside to wait on someone else (ISO 8601), or `false`
  /// once taken back by hand. `Mate.aside` says whether it still holds. Either way a done card no longer ages into 過去.
  public var later: String?
  public var laterAt: Date? { later.flatMap { try? Date($0, strategy: Self.laterFormat) } }
  /// With fractions: a word said in the second before the click must not read as said after it.
  static let laterFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

  /// Moves the card between the list, 「後で見る」 and the archive (`todo.update`). One brought back from the archive keeps
  /// `later: false`, or a done one past `board.doneDays` would go straight back to 過去; one put aside leaves the archive.
  mutating func put(archived: Bool?, later: Bool?) {
    if let archived { self.archived = archived; self.later = archived ? nil : self.later ?? "false" }
    guard let later else { return }
    if later { self.archived = false }
    self.later = later ? Date.now.formatted(Self.laterFormat) : self.later.map { _ in "false" }
  }

  /// A TODO as `todo.add` makes it (owner, 2026-12-24): a request its Mate has not started, put in 「後で見る」. Without a
  /// Project it is the Mate's of no Project, or the owner's first words could not start it.
  static func forLater(path: String, title: String, project: String?) -> ClairTodo {
    ClairTodo(path: path, title: title).with { $0.mate = true; $0.project = project ?? noProject; $0.put(archived: nil, later: true) }
  }

  /// `todo.update done=`: a finished card leaves 「後で見る」. One no Mate ever worked on has nothing to read, so it goes
  /// straight to 過去, and comes back from there when it is opened again.
  mutating func finish(_ on: Bool) {
    done = on
    if on { later = nil }
    if agent == nil { archived = on }
  }

  public static let results = ["ok", "failed"]
  public static let noProject = "none"

  public init(path: String, title: String, priority: Int = 2, due: String? = nil, done: Bool = false) {
    self.path = path; self.title = title; self.priority = priority; self.due = due; self.done = done
  }

  public static func dir(home: URL = .homeDirectory) -> URL { home.appending(path: ".clair/todo") }

  /// Parses the `---` front matter; a file without one is an open priority-2 TODO named after the file.
  public static func parse(path: String, text: String) -> ClairTodo {
    var t = ClairTodo(path: path, title: ((path as NSString).lastPathComponent as NSString).deletingPathExtension, priority: 2, due: nil, done: false)
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return t }
    for line in lines.dropFirst() {
      if line.trimmingCharacters(in: .whitespaces) == "---" { break }
      guard let colon = line.firstIndex(of: ":") else { continue }
      let key = line[..<colon].trimmingCharacters(in: .whitespaces)
      var value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
      if value.hasPrefix("\""), value.count > 1, value.hasSuffix("\"") { value = String(value.dropFirst().dropLast()) }
      else if let hash = value.range(of: " #") { value = value[..<hash.lowerBound].trimmingCharacters(in: .whitespaces) }
      switch key {
      case "title" where !value.isEmpty: t.title = value
      case "priority": t.priority = Int(value) ?? 2
      case "due": t.due = value.isEmpty ? nil : value
      case "done": t.done = value == "true"
      case "mate": t.mate = value == "true"
      case "archived": t.archived = value == "true"
      case "title": break
      case "branch": t.branch = value.isEmpty ? nil : value
      case "pr": t.pr = value.isEmpty ? nil : value
      case "agent": t.agent = value.isEmpty ? nil : value
      case "project": t.project = value.isEmpty ? nil : value
      case "result": t.result = value.isEmpty ? nil : value
      case "note": t.note = value.isEmpty ? nil : value
      case "doneAt": t.doneAt = value.isEmpty ? nil : value
      case "session": t.session = value.isEmpty ? nil : value
      case "checked": t.checked = value.isEmpty ? nil : value
      case "output": t.output = value.isEmpty ? nil : value
      case "pending": t.pending = value.isEmpty ? nil : value
      case "ci": t.ci = value.isEmpty ? nil : value
      case "worktree": t.worktree = value.isEmpty ? nil : value
      case "later": t.later = value.isEmpty ? nil : value
      default: t.extra[key] = value
      }
    }
    return t
  }

  public func with(_ change: (inout ClairTodo) -> Void) -> ClairTodo { var c = self; change(&c); return c }

  static let keys: Set<String> = ["title", "priority", "due", "done", "mate", "archived", "branch", "pr", "agent", "project", "result", "note", "doneAt", "session", "checked", "output", "pending", "ci", "worktree", "later"]

  /// The workflow keys present, in file order.
  var workflow: [(String, String)] {
    [("branch", branch), ("pr", pr), ("agent", agent), ("project", project), ("result", result), ("note", note),
     ("doneAt", doneAt), ("session", session), ("checked", checked), ("output", output), ("pending", pending), ("ci", ci), ("worktree", worktree), ("later", later)]
      .compactMap { k, v in v.map { (k, $0) } }
  }

  /// Front-matter lines (without the `---` fences) and the body after them.
  static func split(_ text: String) -> (meta: [Substring], body: Substring) {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    guard lines.first?.trimmingCharacters(in: .whitespaces) == "---",
          let end = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) else { return ([], Substring(text)) }
    return (Array(lines[1..<end]), Substring(lines[(end + 1)...].joined(separator: "\n")))
  }

  /// `text` with its front matter rewritten from this TODO; the body and unknown keys are kept.
  public func render(onto text: String) -> String {
    let (meta, body) = Self.split(text)
    // One line: a newline in the title would end the front matter early and drop the keys after it (#70).
    let line = title.split(whereSeparator: \.isNewline).joined(separator: " ").replacingOccurrences(of: "\"", with: "'")
    var out = ["---", "title: \"\(line)\"", "priority: \(priority)"]
    if let due { out.append("due: \(due)") }
    out.append("done: \(done)")
    if mate { out.append("mate: true") }
    if archived { out.append("archived: true") }
    // Quoted: a branch or PR URL can hold ` #`, which parse would read as a comment.
    out += workflow.map { k, v in "\(k): \"\(v.split(whereSeparator: \.isNewline).joined(separator: " ").replacingOccurrences(of: "\"", with: "'"))\"" }
    out += meta.filter { line in !Self.keys.contains(line.split(separator: ":").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "") }.map(String.init)
    out.append("---")
    return out.joined(separator: "\n") + "\n" + body
  }

  /// Writes this TODO's front matter into its file, keeping the body; `appendBody` goes on a new line at the end.
  public func save(appendBody: String? = nil) throws {
    let url = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    var text = render(onto: old)
    if let appendBody, !appendBody.isEmpty { text += (text.hasSuffix("\n") ? "" : "\n") + appendBody + "\n" }
    try text.write(to: url, atomically: true, encoding: .utf8)
  }

  /// Why `priority` / `due` cannot be written, or nil when they can.
  public static func invalid(priority: Int?, due: String?, result: String? = nil) -> String? {
    if let result, !result.isEmpty, !results.contains(result) { return "result must be ok or failed" }
    if let priority, !(1...3).contains(priority) { return "priority must be 1, 2 or 3" }
    if let due, !due.isEmpty {
      let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
      if due.count != 10 || f.date(from: due) == nil { return "due must be YYYY-MM-DD" }
    }
    return nil
  }

  /// `path` names an existing TODO file directly in `~/.clair/todo` (no `..`, no other folder).
  public static func isTodoFile(_ path: String, home: URL = .homeDirectory) -> Bool {
    let url = URL(fileURLWithPath: path).standardizedFileURL
    return url.pathExtension == "md" && url.deletingLastPathComponent().path == dir(home: home).standardizedFileURL.path
      && FileManager.default.fileExists(atPath: url.path)
  }

  /// The `todo.*` command reply: Clair's fields plus the file's own keys.
  public var json: [String: Any] {
    var o: [String: Any] = extra
    o["path"] = path; o["title"] = title; o["priority"] = priority; o["due"] = due ?? NSNull(); o["done"] = done
    if mate { o["mate"] = true }
    if archived { o["archived"] = true }
    for (k, v) in workflow { o[k] = v }
    return o
  }

  /// A new file path for `title`: a slug easy to type in a terminal and read in Finder — the title's
  /// ASCII words, lowercased and `-`-joined (at most 5), or today's `YYYY-MM-DD` when it has none —
  /// numbered when the file or its card folder is taken. The title itself lives in the front matter.
  public static func newPath(title: String, home: URL = .homeDirectory) -> String {
    let words = title.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.prefix(5)
    var base = String(words.joined(separator: "-").prefix(40))
    if base.isEmpty {
      let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
      base = f.string(from: Date())
    }
    let dir = dir(home: home)
    return (1...).lazy.map { dir.appending(path: $0 == 1 ? base : "\(base)-\($0)").path }
      .first { !FileManager.default.fileExists(atPath: $0 + ".md") && !FileManager.default.fileExists(atPath: $0) }! + ".md"
  }

  /// Open TODOs first, then priority, then due date (undated last).
  public static func list(home: URL = .homeDirectory) -> [ClairTodo] {
    let dir = dir(home: home)
    let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
    return names.filter { $0.hasSuffix(".md") }.compactMap { name in
      let url = dir.appending(path: name)
      return (try? String(contentsOf: url, encoding: .utf8)).map { parse(path: url.path, text: $0) }
    }.sorted { ($0.done ? 1 : 0, $0.priority, $0.due ?? "~", $0.title) < ($1.done ? 1 : 0, $1.priority, $1.due ?? "~", $1.title) }
  }
}

/// The installable TODO skill. Keep this text identical to `.agents/skills/clair-todo/SKILL.md`.
public enum ClairTodoSkill {
  public static let name = "clair-todo"
  public static let markdown = #"""
---
name: clair-todo
description: Clair's TODO list — one Markdown file per TODO in ~/.clair/todo, shown under 「後で見る」 in Clair's Mate panel. Use whenever the user asks to remember, defer, or add something as a TODO ("あとで", "todoに追加", "やること"), asks what is left to do, or asks to work on / finish a TODO.
---

# Clair TODO

Each TODO is one file `~/.clair/todo/<slug>.md` (slug: short, lowercase, `-`-joined). It is a request to a Mate that has not started: Clair shows it under 「後で見る」 in the Mate panel.

```markdown
---
title: Fix login redirect
priority: 1          # 1 high, 2 normal, 3 low
due: 2026-10-30      # optional, YYYY-MM-DD
done: false
---

Free-form context: why, links, the project path, what was tried, next step.
```

Use the commands (`clair todo list` … or Clair's MCP tools `todo_*`) rather than writing the files; they check the values and keep extra keys such as `kr:`. Edit a file by hand only when Clair is not running.

```sh
clair todo list done=false                     # JSON: path, title, priority, due, done, extra keys; priority → due order
clair todo add title="Fix login" priority=1 due=2026-10-30 body="context"   # project=<Project name | none>; your own Project when left out
clair todo update path=<path> done=true appendBody="result: shipped"   # also title / priority / due ("" clears)
clair todo update path=<path> project=<Project name | none>      # the Project a card belongs to ("none" = no Project, "" clears)
clair todo update path=<path> result=ok note="<one line>"       # the card's agent reports when it finishes (result ok|failed)
```

One card is one agent (#82). The owner opens a TODO in the Mate panel and says what to do; Clair starts one interactive agent in the card's Project that takes it from investigation to a verified result and reports `result` and `note`, and the card moves up into the list of requests. A card's states: not started (no agent), running, waiting on the owner (a decision sheet or a permission prompt), done (`result=ok`) and not done (`result=failed`, or the agent stopped without reporting). A TODO marked `done=true` before any agent ran goes to 「過去」. Agents do not start other agents through cards. Other keys: `branch`, `pr`, `agent` (the card's terminal key), `session` (its conversation, resumed when the card is run again).


## Add

When the user asks for a TODO, add it right away — do not ask for confirmation. Default `priority: 2`, omit `due` unless a date was given (resolve "明日", "金曜" to a date). Put everything a later session needs into the body: the current project path, related files, the request in the user's words.

## List

`todo.list done=false` gives the open ones, sorted by priority, then due date.

## Work on one

When asked to do a TODO (or "次のtodo"), pick the requested one or the open one with the best priority / earliest due, read its file for context, `cd` to the project it names, and do the work. Add progress notes with `appendBody` as you go. When finished, `todo.update path=… done=true appendBody="<short result>"`. Do not delete files unless the user asks.
"""# + "\n"
}
